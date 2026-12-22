import Foundation

/// ZCode Web 远控页面链接的解析与导航分类。
///
/// 纯逻辑、不依赖 UIKit/WebKit，便于单元测试。
public enum RemoteLink {
    public static let appHost = "zcode.z.ai"
    public static let remotePath = "/remote/v4"
    public static let baseURL = URL(string: "https://zcode.z.ai/remote/v4")!

    /// 允许在 WKWebView 内完成导航的域名后缀：应用本体、Z.ai 登录授权、智谱开放平台回调。
    static let inAppHostSuffixes = ["zcode.z.ai", "z.ai", "bigmodel.cn"]
    /// zcode.z.ai 下属于应用本体的路径前缀；其余路径（官网、文档、条款）交给 Safari。
    static let inAppPathPrefixes = ["/remote", "/share", "/cn/share"]
    /// 扫码结果若是 JSON，按这些键依次找链接。
    static let linkKeys = ["url", "link", "href", "qrCodeUrl", "qrcodeUrl"]
    /// 本地调试地址（配合 ZCode 桌面端的 dev 模式）。
    static let localHosts: Set<String> = ["localhost", "127.0.0.1", "0.0.0.0", "[::1]"]

    /// 桌面端二维码指向的设备链接：`https://zcode.z.ai/remote/v4?sid=…&mid=…&name=…&app_version=…`
    public struct DeviceLink: Equatable {
        public let sid: String
        public let mid: String?
        public let name: String?
        public let appVersion: String?
        public let url: URL

        /// 必须带有 `sid` 才算设备链接（裸的 `/remote/v4` 是登录页 / 设备列表页）。
        public init?(url: URL) {
            guard RemoteLink.isRemotePage(url),
                  let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            else { return nil }

            func value(_ key: String) -> String? {
                let item = items.first(where: { $0.name == key })
                guard let raw = item?.value?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !raw.isEmpty else { return nil }
                return raw
            }

            guard let sid = value("sid") else { return nil }
            self.sid = sid
            mid = value("mid")
            name = value("name")
            appVersion = value("app_version")
            self.url = url
        }
    }

    // MARK: - 解析

    /// 把扫码结果 / 手动输入 / 深链参数归一化为远控页面 URL；不是合法远控链接时返回 nil。
    public static func normalize(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let url = pageURL(from: text) { return url }

        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        for key in linkKeys {
            if let value = object[key] as? String, let url = pageURL(from: value) {
                return url
            }
        }
        return nil
    }

    static func pageURL(from text: String) -> URL? {
        guard let url = URLComponents(string: text)?.url, isRemotePage(url) else { return nil }
        return url
    }

    /// 是否是 ZCode 远控页面（`https://zcode.z.ai/remote/v4`，本地调试地址亦认可）。
    public static func isRemotePage(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else { return false }
        let isLocal = localHosts.contains(host)
        let isSecure = scheme == "https" || (scheme == "http" && isLocal)
        return isSecure && (host == appHost || isLocal) && trimmedPath(url) == remotePath
    }

    /// 链接里的设备名（桌面端二维码的 `name` 参数，例如电脑主机名）。
    public static func displayName(of url: URL?) -> String? {
        guard let url else { return nil }
        return DeviceLink(url: url)?.name
    }

    // MARK: - 导航决策

    public enum NavigationDecision: Equatable {
        /// 在 WKWebView 内继续加载
        case allow
        /// 交给系统打开（Safari 或其它 App）
        case openExternally
        /// 丢弃
        case cancel
    }

    /// 决定一次主框架导航在哪里进行。
    ///
    /// - Parameter isUserInitiated: 用户点击链接、或页面为响应用户操作而 `window.open` 的外链传 true；
    ///   脚本跳转、表单提交、OAuth 重定向传 false —— 登录链路上的跨域跳转必须留在 WKWebView 内，
    ///   否则登录态（cookie / localStorage）拿不回来。
    public static func decide(url: URL, isUserInitiated: Bool) -> NavigationDecision {
        guard let scheme = url.scheme?.lowercased() else { return .cancel }
        switch scheme {
        case "about", "blob", "data", "javascript":
            return .allow
        case "http", "https":
            guard let host = url.host?.lowercased() else { return .cancel }
            if localHosts.contains(host) { return .allow }
            guard isZaiHost(host) else {
                return isUserInitiated ? .openExternally : .allow
            }
            // 应用域名下的官网/文档/条款：用户主动点开时交给 Safari，避免离开应用后回退要整页重载
            if host == appHost, isUserInitiated, !isAppPath(url) {
                return .openExternally
            }
            return .allow
        default:
            return isUserInitiated ? .openExternally : .cancel
        }
    }

    static func isZaiHost(_ host: String) -> Bool {
        inAppHostSuffixes.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    static func isAppPath(_ url: URL) -> Bool {
        let path = trimmedPath(url)
        return inAppPathPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func trimmedPath(_ url: URL) -> String {
        var path = url.path
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }
}
