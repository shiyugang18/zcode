import Combine
import Foundation
import UIKit
import WebKit
import ZCodeRemoteCore

/// 原生壳与 H5 远控页面之间的状态桥。
///
/// 持有全局唯一的 WKWebView，向 SwiftUI 发布连接态、加载进度、当前链接、页面主题等。
/// 登录、配对、消息收发全部由页面自己完成，原生层不碰它的协议。
///
/// 所有方法都只在主线程调用（WKWebView 的代理回调本身就在主线程）。
final class RemoteWebModel: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading
        case ready
        /// 首屏都没加载出来（断网、服务不可达），由原生层展示整页错误
        case failed(String)
    }

    /// 以 sheet 呈现的原生页面。
    /// 集中成一个入口：同一时刻只能呈现一个 sheet，应用锁上锁时也只需要把它置空。
    enum Sheet: Identifiable {
        case settings
        case share(items: [Any])
        case safari(URL)

        var id: String {
            switch self {
            case .settings: return "settings"
            case .share: return "share"
            case .safari(let url): return "safari:" + url.absoluteString
            }
        }
    }

    /// 是否处于已连接工作区（首次未配对或主动断开时为 false，展示 Zcode Mobile 工作区连接页）
    @Published private(set) var isConnected = false
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var progress: Double = 0
    @Published private(set) var currentURL: URL?
    /// 当前不在远控页面本身（分享页、整页跳到了别处）且能返回时为 true。
    @Published private(set) var shouldShowBackButton = false
    @Published private(set) var isDarkTheme = true
    @Published var sheet: Sheet?
    @Published var toast: String?

    let webView: WKWebView

    private let settings: AppSettings
    private let navigationDelegate = WebNavigationDelegate()
    private var observations: [NSKeyValueObservation] = []
    private var hasCommittedContent = false
    private var toastDismissal: DispatchWorkItem?
    /// 最近一次打开的完整设备链接（带 sid/mid/name）。
    /// 官方网页加载后会调用 history.replaceState 剥离 query 参数；这里单独保存，
    /// 避免点刷新时重载到无参数的 /remote/v4 触发「Missing or invalid Web remote control relay parameters」。
    private var activeDeviceURL: URL?

    /// 原生壳这一侧的事件记录（最近 80 条），给设置里的“诊断信息”用。
    private(set) var diagnosticLog: [String] = []
    private var lastLoggedAddress: String?

    /// 当前链接里的设备名（优先当前 URL，被 SPA 剥离参数后回退到已保存的 activeDeviceURL）
    var deviceName: String? {
        RemoteLink.displayName(of: currentURL)
            ?? RemoteLink.displayName(of: activeDeviceURL)
            ?? RemoteLink.displayName(of: settings.lastRemoteURL)
    }

    /// 分享 / 复制用的链接：优先带 sid 的完整设备链接。
    var shareURL: URL {
        if let url = currentURL, RemoteLink.DeviceLink(url: url) != nil {
            return url
        }
        if let activeDeviceURL {
            return activeDeviceURL
        }
        return settings.lastRemoteURL ?? RemoteLink.baseURL
    }

    /// 提供给「连接设置」弹窗回显的当前链接字符串。
    var editableURLString: String {
        if let activeDeviceURL {
            return activeDeviceURL.absoluteString
        }
        if let url = currentURL, RemoteLink.DeviceLink(url: url) != nil {
            return url.absoluteString
        }
        if let saved = settings.lastRemoteURL, RemoteLink.DeviceLink(url: saved) != nil {
            return saved.absoluteString
        }
        return settings.recentConnections.first?.urlString ?? ""
    }

    init(settings: AppSettings) {
        self.settings = settings
        isDarkTheme = settings.lastThemeWasDark

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.dataDetectorTypes = []
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = WKWebView(frame: .zero, configuration: configuration)

        super.init()

        navigationDelegate.model = self
        webView.navigationDelegate = navigationDelegate
        webView.uiDelegate = navigationDelegate
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.underPageBackgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.keyboardDismissMode = .interactive
        applyTheme(dark: isDarkTheme)

        observations = [
            webView.observe(\.estimatedProgress, options: .new) { [weak self] webView, _ in
                self?.progress = webView.estimatedProgress
            },
            webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
                self?.currentURLDidChange(to: webView.url)
            },
            webView.observe(\.canGoBack, options: .new) { [weak self] _, _ in
                self?.refreshBackButtonState()
            },
        ]

        DownloadStore.purge()
        log("启动 \(AppIdentity.name) \(AppVersion.display)，\(ProcessInfo.processInfo.operatingSystemVersionString)")

        // 若上次保存过有效连接（且未主动断开），冷启动直接恢复；同时把旧的 lastRemoteURL 迁移进快捷连接列表
        if let saved = settings.lastRemoteURL {
            if let device = RemoteLink.DeviceLink(url: saved) {
                activeDeviceURL = saved
                if settings.recentConnections.isEmpty {
                    settings.saveRecentConnection(url: saved, deviceName: device.name)
                }
            }
            if settings.autoConnectOnLaunch {
                open(saved)
            }
        }
    }

    // MARK: - 导航

    func openInitial() {
        open(activeDeviceURL ?? settings.lastRemoteURL ?? settings.recentConnections.first?.url ?? RemoteLink.baseURL)
    }

    func open(_ url: URL) {
        isConnected = true
        settings.autoConnectOnLaunch = true
        hasCommittedContent = false
        phase = .loading
        if RemoteLink.DeviceLink(url: url) != nil {
            activeDeviceURL = url
        }
        remember(url)
        log("打开 \(Diagnostics.describe(url))")
        webView.load(URLRequest(url: url))
    }

    /// 断开当前工作区并返回 Zcode Mobile 首页；保留已扫码的历史连接以便下次一键快捷进入。
    func disconnect() {
        webView.stopLoading()
        hasCommittedContent = false
        isConnected = false
        settings.autoConnectOnLaunch = false
        phase = .idle
        progress = 0
        currentURL = nil
        shouldShowBackButton = false
        log("已断开当前工作区连接（保留历史快捷连接）")
    }

    func reload() {
        // 关键修复：官方 ZCode 页面连接后会用 history.replaceState 清除地址栏的 ?sid=...&mid=... 参数，
        // 此时直接调 webView.reload() 会重新请求裸的 /remote/v4，导致页面报
        // "Missing or invalid Web remote control relay parameters."（手机连接已失效）。
        // 因此当检测到当前在 /remote/v4 且缺少 sid 时，改用已保存的完整设备链接重新加载。
        if let current = webView.url,
           RemoteLink.isRemotePage(current),
           RemoteLink.DeviceLink(url: current) == nil,
           let preserved = preservedDeviceURL {
            log("使用已保存的完整设备链接重新加载（避免丢失远控参数）")
            open(preserved)
            return
        }

        guard let url = webView.url else {
            openInitial()
            return
        }
        if hasCommittedContent {
            webView.reload()
        } else {
            open(url)
        }
    }

    /// 切换网页内的会话/任务侧边栏（避免误跳转到无参数的 /remote/v4 触发参数缺失报错）。
    func toggleSidebar() {
        let js = """
        (function() {
            function isVisible(el) {
                if (!el) return false;
                var style = window.getComputedStyle(el);
                if (style.display === 'none' || style.visibility === 'hidden' || parseFloat(style.opacity) === 0) return false;
                var r = el.getBoundingClientRect();
                return r.width > 8 && r.height > 8;
            }
            function triggerClick(el) {
                try {
                    var r = el.getBoundingClientRect();
                    var opts = { bubbles: true, cancelable: true, view: window, clientX: r.left + r.width / 2, clientY: r.top + r.height / 2 };
                    el.dispatchEvent(new PointerEvent('pointerdown', opts));
                    el.dispatchEvent(new MouseEvent('mousedown', opts));
                    el.dispatchEvent(new PointerEvent('pointerup', opts));
                    el.dispatchEvent(new MouseEvent('mouseup', opts));
                    el.click();
                } catch (e) {
                    el.click();
                }
            }
            function clickableAncestor(el) {
                var cur = el;
                for (var depth = 0; cur && depth < 5; depth++) {
                    if (cur.tagName === 'BUTTON' || cur.tagName === 'A' || cur.getAttribute('role') === 'button') return cur;
                    if (window.getComputedStyle(cur).cursor === 'pointer') return cur;
                    cur = cur.parentElement;
                }
                return null;
            }

            // 1) 显式语义选择器（aria-label / title / data-testid）
            var semanticSelectors = [
                'button[aria-label*="sidebar" i]',
                'button[aria-label*="侧边栏"]',
                'button[aria-label*="会话"]',
                'button[aria-label*="任务列表"]',
                'button[aria-label*="menu" i]',
                'button[aria-label*="菜单"]',
                'button[aria-label*="返回"]',
                'button[aria-label*="back" i]',
                'button[title*="侧边栏"]',
                'button[title*="sidebar" i]',
                'button[title*="返回"]',
                '[data-testid*="sidebar" i]',
                '[data-testid*="drawer" i]',
                '[data-testid*="menu" i]',
                '[role="button"][aria-label*="sidebar" i]',
                '[role="button"][aria-label*="侧边栏"]'
            ];
            for (var i = 0; i < semanticSelectors.length; i++) {
                var el = document.querySelector(semanticSelectors[i]);
                if (isVisible(el)) {
                    triggerClick(el);
                    return 'clicked:' + semanticSelectors[i];
                }
            }

            // 2) Lucide / 常见图标类（panel-left / menu / chevron-left / arrow-left）
            var iconSelectors = [
                'svg.lucide-panel-left',
                'svg.lucide-panel-left-open',
                'svg.lucide-panel-left-close',
                'svg.lucide-sidebar',
                'svg.lucide-menu',
                'svg.lucide-align-left',
                'svg.lucide-arrow-left',
                'svg.lucide-chevron-left'
            ];
            for (var j = 0; j < iconSelectors.length; j++) {
                var svg = document.querySelector(iconSelectors[j]);
                if (isVisible(svg)) {
                    var target = clickableAncestor(svg) || svg;
                    var sr = target.getBoundingClientRect();
                    if (sr.top < 120 && sr.left < 120) {
                        triggerClick(target);
                        return 'clicked:' + iconSelectors[j];
                    }
                }
            }

            // 3) 顶部左侧区域内的图标按钮（排除列表项，只匹配紧凑图标按钮）
            var candidates = Array.from(document.querySelectorAll('header button, nav button, header [role="button"], nav [role="button"], button, [role="button"]'));
            var topLeft = candidates.find(function(el) {
                if (!isVisible(el)) return false;
                var r = el.getBoundingClientRect();
                if (r.top < 0 || r.top > 96 || r.left < 0 || r.left > 84) return false;
                if (r.width < 18 || r.width > 72 || r.height < 18 || r.height > 72) return false;
                var text = (el.innerText || '').trim();
                return text.length === 0 || text === '返回' || text.toLowerCase() === 'back';
            });
            if (topLeft) {
                triggerClick(topLeft);
                return 'clicked:topLeft';
            }

            // 4) 判断是否已经停留在任务/会话列表页或登录页
            var bodyText = (document.body && document.body.innerText) ? document.body.innerText : '';
            if (bodyText.indexOf('登录') !== -1 && (bodyText.indexOf('授权登录') !== -1 || bodyText.indexOf('Sign in') !== -1)) {
                return 'login_page';
            }
            if (bodyText.indexOf('任务列表') !== -1 || bodyText.indexOf('新建任务') !== -1 || bodyText.indexOf('New Task') !== -1) {
                return 'already_on_list';
            }

            // 5) 兜底：派发快捷键 Cmd+B / Ctrl+B
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'b', code: 'KeyB', metaKey: true, bubbles: true }));
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'b', code: 'KeyB', ctrlKey: true, bubbles: true }));
            return 'no_target';
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self else { return }
            let outcome = result as? String ?? "nil"
            self.log("切换会话侧边栏 → \(outcome)")
            switch outcome {
            case "already_on_list":
                self.showToast(tr("当前已在会话列表", "Already on conversations list"))
            case "login_page":
                self.showToast(tr("请先登录后查看会话列表", "Sign in first to view conversations"))
            case "no_target":
                self.showToast(tr("当前页面无可切换的侧边栏", "No sidebar toggle available on this page"))
            default:
                break
            }
        }
    }

    /// 回到上一个页面。只有在发生过整页跳转、页面里又没有自己的返回入口时才用得上。
    func goBack() {
        webView.goBack()
    }

    /// 页面里点开的外链：http(s) 用应用内浏览器打开，不离开 App（退后台会断开远控连接）；
    /// 其它协议（电话、邮件、第三方 App）交给系统。
    func openExternal(_ url: URL) {
        let scheme = url.scheme?.lowercased()
        if scheme == "http" || scheme == "https" {
            log("外链用应用内浏览器打开 \(Diagnostics.describe(url))")
            sheet = .safari(url)
        } else {
            log("外链交给系统 \(scheme ?? "?")://…")
            UIApplication.shared.open(url)
        }
    }

    /// 菜单里的“在 Safari 中打开”：这个是用户明确要去 Safari。
    func openInSafari() {
        UIApplication.shared.open(shareURL)
    }

    func copyLink() {
        UIPasteboard.general.string = shareURL.absoluteString
        showToast(tr("链接已复制", "Link copied"))
    }

    func shareLink() {
        sheet = .share(items: [shareURL])
    }

    // MARK: - 前后台

    func sceneDidEnterBackground() {
        if isConnected {
            persistCurrentURL()
        }
    }

    func sceneDidBecomeActive() {
        if isConnected {
            refreshTheme()
        }
    }

    // MARK: - 网站数据

    /// 退出登录并清掉缓存（含 localStorage 里的登录态与已配对设备），并回到连接首页。
    func clearWebsiteData() {
        let store = webView.configuration.websiteDataStore
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { [weak self] in
            self?.activeDeviceURL = nil
            self?.settings.clearRecentConnections()
            self?.disconnect()
            self?.showToast(tr("已清除登录态与网站数据", "Signed out and cleared website data"))
        }
    }

    // MARK: - 主题

    /// 页面把主题存在 `localStorage` 里，键和取值见 `PageTheme`。
    func refreshTheme() {
        guard hasCommittedContent,
              let url = webView.url,
              url.host?.lowercased() == RemoteLink.appHost
        else { return }
        webView.evaluateJavaScript("localStorage.getItem('\(PageTheme.storageKey)')") { [weak self] value, _ in
            self?.applyTheme(preference: value as? String)
        }
    }

    private func applyTheme(preference: String?) {
        let systemIsDark = webView.traitCollection.userInterfaceStyle == .dark
        let dark = PageTheme.isDark(preference: preference, systemIsDark: systemIsDark)
        log("主题 → \(dark ? "深色" : "浅色")（页面设置 \(preference ?? "缺省")）")
        applyTheme(dark: dark)
    }

    private func applyTheme(dark: Bool) {
        isDarkTheme = dark
        settings.lastThemeWasDark = dark
        webView.backgroundColor = dark ? .remoteDarkBackground : .remoteLightBackground
    }

    // MARK: - 状态持久化

    func persistCurrentURL() {
        if let activeDeviceURL {
            remember(activeDeviceURL)
        } else if let url = webView.url {
            remember(url)
        }
    }

    private var preservedDeviceURL: URL? {
        if let activeDeviceURL, RemoteLink.DeviceLink(url: activeDeviceURL) != nil {
            return activeDeviceURL
        }
        if let saved = settings.lastRemoteURL, RemoteLink.DeviceLink(url: saved) != nil {
            return saved
        }
        if let recent = settings.recentConnections.first?.url, RemoteLink.DeviceLink(url: recent) != nil {
            return recent
        }
        return nil
    }

    private func currentURLDidChange(to url: URL?) {
        currentURL = url
        refreshBackButtonState()
        let address = Diagnostics.describe(url)
        if address != lastLoggedAddress {
            lastLoggedAddress = address
            log("地址 → \(address)")
        }
        if isConnected, let url {
            remember(url)
        }
    }

    private func refreshBackButtonState() {
        let onRemotePage = webView.url.map(RemoteLink.isRemotePage) ?? false
        shouldShowBackButton = webView.canGoBack && !onRemotePage
    }

    /// 保存可恢复的链接：始终优先保留带 sid/mid 的设备链接，绝不让 SPA 剥离参数后的裸 /remote/v4 覆盖它。
    private func remember(_ url: URL) {
        guard RemoteLink.isRestorable(url) else { return }
        if let device = RemoteLink.DeviceLink(url: url) {
            activeDeviceURL = url
            settings.lastRemoteURL = url
            settings.saveRecentConnection(url: url, deviceName: device.name)
        } else if activeDeviceURL == nil && settings.lastRemoteURL == nil {
            settings.lastRemoteURL = url
        }
    }

    // MARK: - 由 WebNavigationDelegate 回调

    func navigationDidStart() {
        guard isConnected else { return }
        phase = .loading
    }

    func navigationDidCommit() {
        guard isConnected else { return }
        hasCommittedContent = true
        phase = .ready
        refreshTheme()
    }

    func navigationDidFinish() {
        guard isConnected else { return }
        if hasCommittedContent {
            phase = .ready
        }
        refreshTheme()
    }

    func navigationDidFail(_ error: Error) {
        guard isConnected else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            if hasCommittedContent {
                phase = .ready
            }
            return
        }
        log("加载失败 \(nsError.domain) \(nsError.code)：\(Diagnostics.describe(webView.url))")
        if hasCommittedContent {
            phase = .ready
            showToast(tr("加载失败，请检查网络后重试", "Failed to load. Check your network and try again."))
        } else {
            phase = .failed(Self.failureMessage(for: error))
        }
    }

    func contentProcessDidTerminate() {
        guard isConnected else { return }
        log("网页进程被系统回收，重新加载")
        hasCommittedContent = false
        reload()
    }

    func downloadDidFinish(_ fileURL: URL) {
        log("下载完成 \(fileURL.lastPathComponent)")
        showToast(tr("已下载 \(fileURL.lastPathComponent)", "Downloaded \(fileURL.lastPathComponent)"))
        sheet = .share(items: [fileURL])
    }

    func downloadDidFail(_ error: Error) {
        let nsError = error as NSError
        log("下载失败 \(nsError.domain) \(nsError.code)")
        showToast(tr("下载失败：\(error.localizedDescription)", "Download failed: \(error.localizedDescription)"))
    }

    // MARK: - 诊断

    /// 记一条原生壳事件。地址一律经过 `Diagnostics.describe` 脱敏。
    func log(_ event: String) {
        diagnosticLog.append("\(Self.logStamp.string(from: Date())) \(event)")
        if diagnosticLog.count > 80 {
            diagnosticLog.removeFirst(diagnosticLog.count - 80)
        }
    }

    var diagnosticText: String {
        "\(AppIdentity.name) \(AppVersion.display) · \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
            + diagnosticLog.joined(separator: "\n")
    }

    private static let logStamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    // MARK: - Toast

    func showToast(_ text: String) {
        toastDismissal?.cancel()
        toast = text
        let dismissal = DispatchWorkItem { [weak self] in
            self?.toast = nil
        }
        toastDismissal = dismissal
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: dismissal)
    }

    private static func failureMessage(for error: Error) -> String {
        let nsError = error as NSError
        let networkCodes = [
            NSURLErrorNotConnectedToInternet,
            NSURLErrorNetworkConnectionLost,
            NSURLErrorCannotConnectToHost,
            NSURLErrorCannotFindHost,
            NSURLErrorDNSLookupFailed,
            NSURLErrorTimedOut,
            NSURLErrorDataNotAllowed,
        ]
        if nsError.domain == NSURLErrorDomain, networkCodes.contains(nsError.code) {
            return tr("无法连接到服务器，请检查手机网络。",
                      "Cannot reach the server. Check your phone's network connection.")
        }
        return nsError.localizedDescription
    }
}
