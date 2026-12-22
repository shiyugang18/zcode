import Combine
import Foundation
import UIKit
import WebKit
import ZCodeRemoteCore

/// 原生壳与 H5 远控页面之间的状态桥。
///
/// 持有全局唯一的 WKWebView，向 SwiftUI 发布加载进度、当前链接、页面主题等。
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

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var progress: Double = 0
    @Published private(set) var currentURL: URL?
    /// 当前不在远控页面本身（分享页、整页跳到了别处）且能返回时为 true，工具栏显示返回键。
    /// 远控页面自己不显示：登录跳转会在历史里留下 OAuth 中间页，在主页上点返回只会掉进那些页面。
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

    /// 原生壳这一侧的事件记录（最近 80 条），给设置里的“诊断信息”用。
    /// 故意不是 @Published：只在打开面板时读一次，不让每次导航都触发界面刷新。
    private(set) var diagnosticLog: [String] = []
    private var lastLoggedAddress: String?

    /// 当前链接里的设备名（桌面端二维码的 `name` 参数）
    var deviceName: String? { RemoteLink.displayName(of: currentURL) }

    /// 分享 / 复制用的链接：优先当前的设备链接，否则回退到上次记录或默认链接。
    var shareURL: URL {
        if let url = currentURL, RemoteLink.DeviceLink(url: url) != nil {
            return url
        }
        return settings.lastRemoteURL ?? DefaultRemote.initialURL
    }

    init(settings: AppSettings) {
        self.settings = settings
        isDarkTheme = settings.lastThemeWasDark

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()      // 持久化：登录态、已配对设备都保留
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.dataDetectorTypes = []            // 聊天里的数字别被自动识别成电话号码
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = WKWebView(frame: .zero, configuration: configuration)

        super.init()

        navigationDelegate.model = self
        webView.navigationDelegate = navigationDelegate
        webView.uiDelegate = navigationDelegate
        webView.allowsBackForwardNavigationGestures = true   // 整页跳转后可从左边缘右滑返回
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.underPageBackgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .never   // 安全区已由 SwiftUI 让出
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
        log("启动 ZCode Remote \(AppVersion.display)，\(ProcessInfo.processInfo.operatingSystemVersionString)")
        openInitial()
    }

    // MARK: - 导航

    func openInitial() {
        open(settings.lastRemoteURL ?? DefaultRemote.initialURL)
    }

    func open(_ url: URL) {
        hasCommittedContent = false
        phase = .loading
        log("打开 \(Diagnostics.describe(url))")
        webView.load(URLRequest(url: url))
    }

    func reload() {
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

    /// 设备列表页（登录后可以换一台电脑）
    func openDeviceList() {
        open(RemoteLink.baseURL)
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
        persistCurrentURL()
    }

    func sceneDidBecomeActive() {
        // 回到前台：页面主题可能已被用户切换，同步原生外观
        refreshTheme()
    }

    // MARK: - 网站数据

    /// 退出登录并清掉缓存（含 localStorage 里的登录态与已配对设备）
    func clearWebsiteData() {
        let store = webView.configuration.websiteDataStore
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { [weak self] in
            self?.hasCommittedContent = false
            self?.openInitial()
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
        if let url = webView.url {
            remember(url)
        }
    }

    private func currentURLDidChange(to url: URL?) {
        currentURL = url
        refreshBackButtonState()
        // 登录链路上每一次跳转都会经过这里，排查登录问题全靠这几行
        let address = Diagnostics.describe(url)
        if address != lastLoggedAddress {
            lastLoggedAddress = address
            log("地址 → \(address)")
        }
        if let url {
            remember(url)
        }
    }

    private func refreshBackButtonState() {
        let onRemotePage = webView.url.map(RemoteLink.isRemotePage) ?? false
        shouldShowBackButton = webView.canGoBack && !onRemotePage
    }

    /// 只记设备链接和裸的远控页面，判定规则在 `RemoteLink.isRestorable`。
    private func remember(_ url: URL) {
        guard RemoteLink.isRestorable(url) else { return }
        settings.lastRemoteURL = url
    }

    // MARK: - 由 WebNavigationDelegate 回调

    func navigationDidStart() {
        phase = .loading
    }

    func navigationDidCommit() {
        hasCommittedContent = true
        phase = .ready
        refreshTheme()
    }

    func navigationDidFinish() {
        if hasCommittedContent {
            phase = .ready
        }
        refreshTheme()
    }

    func navigationDidFail(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            // 我们主动取消的导航（外链交给 Safari 等），不算失败
            if hasCommittedContent {
                phase = .ready
            }
            return
        }
        log("加载失败 \(nsError.domain) \(nsError.code)：\(Diagnostics.describe(webView.url))")
        if hasCommittedContent {
            // 页面还在，只是这次跳转失败：打个提示即可
            phase = .ready
            showToast(tr("加载失败，请检查网络后重试", "Failed to load. Check your network and try again."))
        } else {
            phase = .failed(Self.failureMessage(for: error))
        }
    }

    func contentProcessDidTerminate() {
        // 后台内存吃紧时 WebKit 会杀掉内容进程，回到前台后整体重载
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
        "ZCode Remote \(AppVersion.display) · \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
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
