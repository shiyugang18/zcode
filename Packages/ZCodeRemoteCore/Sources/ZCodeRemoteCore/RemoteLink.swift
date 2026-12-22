import Foundation

/// ZCode Web 远控页面链接的解析与导航分类。
///
/// 纯逻辑、不依赖 UIKit/WebKit，便于单元测试。
public enum RemoteLink {
    public static let appHost = "zcode.z.ai"
    public static let remotePath = "/remote/v4"
    public static let baseURL = URL(string: "https://zcode.z.ai/remote/v4")!

    /// zcode.z.ai 下属于应用本体的路径前缀；其余路径（官网、文档、条款）不属于应用。
    static let appPathPrefixes = ["/remote", "/share", "/cn/share"]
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

    /// 是否是应用自己的页面：应用域名（或本地调试地址）+ 应用路径。
    /// 远控页面、登录页、会话分享页都是；官网、文档不是。
    public static func isAppPage(_ url: URL?) -> Bool {
        guard let url, let host = url.host?.lowercased() else { return false }
        guard host == appHost || localHosts.contains(host) else { return false }
        return hasAppPath(url)
    }

    /// 这个地址能不能当作“下次启动直接打开”的链接：只认设备链接和不带参数的远控页面。
    ///
    /// OAuth 回调（`/remote/v4?code=…&state=…`）是一次性的，记下来下次启动会重放一个失效的 code。
    public static func isRestorable(_ url: URL) -> Bool {
        guard isRemotePage(url) else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.isEmpty || DeviceLink(url: url) != nil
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
        /// 离开当前页面打开（应用内浏览器或其它 App）
        case openExternally
        /// 丢弃
        case cancel
    }

    /// 决定一次主框架导航在哪里进行。
    ///
    /// 只有“在应用页面里、用户主动点开的、不属于应用本体的 http(s) 链接”才会 `openExternally`，
    /// 例如聊天内容里的文档和社区链接。其余一律留在 WKWebView 内：
    ///
    /// - 脚本跳转、表单提交、OAuth 重定向：登录链路上的跨域跳转，跳出去登录态就回不来；
    /// - 当前不在应用页面（比如正停在 `chat.z.ai` 的登录授权页）：这时的任何跳转都属于登录流程，
    ///   哪怕是普通链接也不能打断。
    ///
    /// - Parameters:
    ///   - isUserInitiated: 用户点击链接、或页面为响应用户操作而 `window.open` 的外链为 true。
    ///   - isOnAppPage: 当前停留的页面是否是应用自己的页面，见 `isAppPage(_:)`。
    public static func decide(url: URL,
                              isUserInitiated: Bool,
                              isOnAppPage: Bool = true) -> NavigationDecision {
        guard let scheme = url.scheme?.lowercased() else { return .cancel }
        switch scheme {
        case "about", "blob", "data", "javascript":
            return .allow
        case "http", "https":
            guard let host = url.host?.lowercased() else { return .cancel }
            if localHosts.contains(host) { return .allow }
            guard isUserInitiated, isOnAppPage, !isAppPage(url) else { return .allow }
            return .openExternally
        default:
            return isUserInitiated ? .openExternally : .cancel
        }
    }

    static func hasAppPath(_ url: URL) -> Bool {
        let path = trimmedPath(url)
        return appPathPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func trimmedPath(_ url: URL) -> String {
        var path = url.path
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }
}

/// 远控页面的主题偏好。页面把它存在 `localStorage["zcode-theme"]`，
/// 取值 zai-dark / zai-light / dark / light / system，缺省为 zai-dark。
public enum PageTheme {
    public static let storageKey = "zcode-theme"

    /// 把页面的主题偏好折算成深色 / 浅色。
    public static func isDark(preference: String?, systemIsDark: Bool) -> Bool {
        switch preference {
        case "light", "zai-light":
            return false
        case "system":
            return systemIsDark
        default:
            return true
        }
    }
}
