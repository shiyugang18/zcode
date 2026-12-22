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

    /// 需要弹系统分享面板的内容：下载完成的文件、当前链接
    struct ShareRequest: Identifiable {
        let id = UUID()
        let items: [Any]
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var progress: Double = 0
    @Published private(set) var currentURL: URL?
    /// 当前不在远控页面本身（分享页、整页跳到了别处）且能返回时为 true，工具栏显示返回键。
    /// 远控页面自己不显示：登录跳转会在历史里留下 OAuth 中间页，在主页上点返回只会掉进那些页面。
    @Published private(set) var shouldShowBackButton = false
    @Published private(set) var isDarkTheme = true
    @Published var shareRequest: ShareRequest?
    @Published var toast: String?

    let webView: WKWebView

    private let settings: AppSettings
    private let navigationDelegate = WebNavigationDelegate()
    private var observations: [NSKeyValueObservation] = []
    private var hasCommittedContent = false
    private var toastDismissal: DispatchWorkItem?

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
            webView.observe(\.canGoBack, options: .new) { [weak self] webView, _ in
                self?.refreshBackButtonState()
            },
        ]

        DownloadStore.purge()
        openInitial()
    }

    // MARK: - 导航

    func openInitial() {
        open(settings.lastRemoteURL ?? DefaultRemote.initialURL)
    }

    func open(_ url: URL) {
        hasCommittedContent = false
        phase = .loading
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

    func openInSafari() {
        UIApplication.shared.open(shareURL)
    }

    func copyLink() {
        UIPasteboard.general.string = shareURL.absoluteString
        showToast(tr("链接已复制", "Link copied"))
    }

    func shareLink() {
        shareRequest = ShareRequest(items: [shareURL])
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

    /// 页面把主题存在 `localStorage["zcode-theme"]`（zai-dark / zai-light / dark / light / system）。
    func refreshTheme() {
        guard hasCommittedContent,
              let url = webView.url,
              url.host?.lowercased() == RemoteLink.appHost
        else { return }
        webView.evaluateJavaScript("localStorage.getItem('zcode-theme')") { [weak self] value, _ in
            self?.applyTheme(preference: value as? String)
        }
    }

    private func applyTheme(preference: String?) {
        let dark: Bool
        switch preference {
        case "light", "zai-light":
            dark = false
        case "system":
            dark = webView.traitCollection.userInterfaceStyle == .dark
        default:
            dark = true     // 页面默认 zai-dark
        }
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
        if let url {
            remember(url)
        }
    }

    private func refreshBackButtonState() {
        let onRemotePage = webView.url.map(RemoteLink.isRemotePage) ?? false
        shouldShowBackButton = webView.canGoBack && !onRemotePage
    }

    /// 只记设备链接和裸的设备列表页；OAuth 回调（`/remote/v4?code=…&state=…`）是一次性的，记下来下次启动会出错。
    private func remember(_ url: URL) {
        guard RemoteLink.isRemotePage(url) else { return }
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if !queryItems.isEmpty {
            guard RemoteLink.DeviceLink(url: url) != nil else { return }
        }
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
        hasCommittedContent = false
        reload()
    }

    func downloadDidFinish(_ fileURL: URL) {
        showToast(tr("已下载 \(fileURL.lastPathComponent)", "Downloaded \(fileURL.lastPathComponent)"))
        shareRequest = ShareRequest(items: [fileURL])
    }

    func downloadDidFail(_ error: Error) {
        showToast(tr("下载失败：\(error.localizedDescription)", "Download failed: \(error.localizedDescription)"))
    }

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
