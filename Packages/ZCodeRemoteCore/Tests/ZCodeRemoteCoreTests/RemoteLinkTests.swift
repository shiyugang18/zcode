import XCTest
@testable import ZCodeRemoteCore

final class RemoteLinkTests: XCTestCase {
    private let deviceLink =
        "https://zcode.z.ai/remote/v4?sid=d_ABC123&mid=11111111-2222-3333-4444-555555555555&name=DESKTOP-TEST&app_version=4.2.1"

    private func url(_ string: String) -> URL {
        guard let url = URL(string: string) else {
            fatalError("无效的测试 URL: \(string)")
        }
        return url
    }

    // MARK: - normalize

    func testNormalizeAcceptsDeviceLink() {
        XCTAssertEqual(RemoteLink.normalize(deviceLink)?.absoluteString, deviceLink)
    }

    func testNormalizeAcceptsBareRemotePage() {
        XCTAssertEqual(RemoteLink.normalize("https://zcode.z.ai/remote/v4"), RemoteLink.baseURL)
    }

    func testNormalizeTrimsWhitespaceAndAcceptsTrailingSlash() throws {
        let result = try XCTUnwrap(RemoteLink.normalize("  https://zcode.z.ai/remote/v4/?sid=d_X \n"))
        // 注意 URL.path 会去掉末尾斜杠，所以用 absoluteString 断言；只比较前缀，不赌斜杠是否被保留
        XCTAssertTrue(result.absoluteString.hasPrefix("https://zcode.z.ai/remote/v4/?sid=d_X"),
                      "actual: \(result.absoluteString)")
        XCTAssertTrue(RemoteLink.isRemotePage(result))
        XCTAssertEqual(RemoteLink.DeviceLink(url: result)?.sid, "d_X")
    }

    func testNormalizeParsesJSONWrappedLink() {
        let json = #"{"url":"\#(deviceLink)","name":"x"}"#
        XCTAssertEqual(RemoteLink.normalize(json)?.absoluteString, deviceLink)
    }

    func testNormalizeRejectsForeignPagesAndGarbage() {
        XCTAssertNil(RemoteLink.normalize("https://example.com/remote/v4?sid=d_X"))
        XCTAssertNil(RemoteLink.normalize("https://zcode.z.ai/docs"))
        XCTAssertNil(RemoteLink.normalize("http://zcode.z.ai/remote/v4?sid=d_X"))
        XCTAssertNil(RemoteLink.normalize("https://zcode.z.ai.evil.com/remote/v4?sid=d_X"))
        XCTAssertNil(RemoteLink.normalize(""))
        XCTAssertNil(RemoteLink.normalize("   "))
        XCTAssertNil(RemoteLink.normalize("hello"))
        XCTAssertNil(RemoteLink.normalize(#"{"foo":1}"#))
    }

    /// 桌面端 buildWebRemoteControlExternalQrUrl 的产出：sid / mid / name / app_version 四个参数。
    func testNormalizeAcceptsExactlyWhatTheDesktopQrEncodes() throws {
        let qr = url("https://zcode.z.ai/remote/v4?sid=d_LIVE&mid=8f14e45f-ceea-467a-9fc1-5a1d3b4c5e6f"
                     + "&name=DESKTOP-GA39INA&app_version=4.2.1")
        let result = try XCTUnwrap(RemoteLink.normalize(qr.absoluteString))
        let link = try XCTUnwrap(RemoteLink.DeviceLink(url: result))
        XCTAssertEqual(link.sid, "d_LIVE")
        XCTAssertEqual(link.name, "DESKTOP-GA39INA")
        XCTAssertEqual(link.appVersion, "4.2.1")
        XCTAssertEqual(RemoteLink.displayName(of: result), "DESKTOP-GA39INA")
    }

    // MARK: - DeviceLink

    func testDeviceLinkParsesQuery() throws {
        let link = try XCTUnwrap(RemoteLink.DeviceLink(url: url(deviceLink)))
        XCTAssertEqual(link.sid, "d_ABC123")
        XCTAssertEqual(link.mid, "11111111-2222-3333-4444-555555555555")
        XCTAssertEqual(link.name, "DESKTOP-TEST")
        XCTAssertEqual(link.appVersion, "4.2.1")
        XCTAssertEqual(link.url, url(deviceLink))
    }

    func testDeviceLinkRequiresSid() {
        XCTAssertNil(RemoteLink.DeviceLink(url: RemoteLink.baseURL))
        XCTAssertNil(RemoteLink.DeviceLink(url: url("https://zcode.z.ai/remote/v4?mid=123&name=X")))
        XCTAssertNil(RemoteLink.DeviceLink(url: url("https://zcode.z.ai/remote/v4?sid=%20&name=X")))
    }

    func testDisplayName() {
        XCTAssertEqual(RemoteLink.displayName(of: url(deviceLink)), "DESKTOP-TEST")
        XCTAssertNil(RemoteLink.displayName(of: RemoteLink.baseURL))
        XCTAssertNil(RemoteLink.displayName(of: nil))
    }

    // MARK: - isRemotePage / isAppPage / isRestorable

    func testIsRemotePage() {
        XCTAssertTrue(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v4")))
        XCTAssertTrue(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v4?sid=d_X")))
        XCTAssertTrue(RemoteLink.isRemotePage(url("https://ZCODE.Z.AI/remote/v4/")))
        XCTAssertTrue(RemoteLink.isRemotePage(url("http://localhost:3000/remote/v4?sid=d_X")))
        XCTAssertFalse(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v3")))
        XCTAssertFalse(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v4/extra")))
        XCTAssertFalse(RemoteLink.isRemotePage(url("https://chat.z.ai/remote/v4")))
    }

    func testIsAppPage() {
        // 远控页面、登录页（同一个地址）、分享页、回调页都是应用自己的页面
        XCTAssertTrue(RemoteLink.isAppPage(url(deviceLink)))
        XCTAssertTrue(RemoteLink.isAppPage(RemoteLink.baseURL))
        XCTAssertTrue(RemoteLink.isAppPage(url("https://zcode.z.ai/cn/share/abc123")))
        XCTAssertTrue(RemoteLink.isAppPage(url("https://zcode.z.ai/share/callback?code=1")))
        XCTAssertTrue(RemoteLink.isAppPage(url("http://localhost:3000/remote/v4?sid=d_X")))
        // 官网、文档、登录授权页、别的域名都不是
        XCTAssertFalse(RemoteLink.isAppPage(url("https://zcode.z.ai/docs")))
        XCTAssertFalse(RemoteLink.isAppPage(url("https://zcode.z.ai/")))
        XCTAssertFalse(RemoteLink.isAppPage(url("https://zcode.z.ai.evil.com/remote/v4?sid=d_X")))
        XCTAssertFalse(RemoteLink.isAppPage(url("https://chat.z.ai/auth?client_id=x")))
        XCTAssertFalse(RemoteLink.isAppPage(url("https://docs.z.ai/devpack/overview")))
        XCTAssertFalse(RemoteLink.isAppPage(nil))
    }

    func testIsRestorable() {
        // 设备链接和裸的远控页面：可以当下次启动的入口
        XCTAssertTrue(RemoteLink.isRestorable(url(deviceLink)))
        XCTAssertTrue(RemoteLink.isRestorable(RemoteLink.baseURL))
        // OAuth 回调带着一次性的 code / state，绝不能记下来
        XCTAssertFalse(RemoteLink.isRestorable(url("https://zcode.z.ai/remote/v4?code=c&state=s")))
        XCTAssertFalse(RemoteLink.isRestorable(url("https://zcode.z.ai/remote/v4?state=s")))
        // 带了参数却不是设备链接的，一律不认
        XCTAssertFalse(RemoteLink.isRestorable(url("https://zcode.z.ai/remote/v4?mid=1")))
        XCTAssertFalse(RemoteLink.isRestorable(url("https://zcode.z.ai/remote/v4?sid=%20")))
        // 别的页面
        XCTAssertFalse(RemoteLink.isRestorable(url("https://zcode.z.ai/cn/share/abc123")))
        XCTAssertFalse(RemoteLink.isRestorable(url("https://chat.z.ai/remote/v4?sid=d_X")))
    }

    // MARK: - decide：在应用页面里

    func testLinksClickedInsideTheAppPage() {
        // 文档、社区、Z.ai 系的其它站点：离开当前页面打开
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/docs"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/terms"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("https://discord.gg/abc"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("https://docs.z.ai/devpack/overview"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("https://chat.z.ai/"), isUserInitiated: true, isOnAppPage: true), .openExternally)

        // 应用自己的页面（另一台电脑的链接、分享页）：留在应用内
        XCTAssertEqual(RemoteLink.decide(url: url(deviceLink), isUserInitiated: true, isOnAppPage: true), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/cn/share/abc123"), isUserInitiated: true, isOnAppPage: true), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("http://localhost:3000/x"), isUserInitiated: true, isOnAppPage: true), .allow)
    }

    func testScriptedNavigationsStayInWebView() {
        // 脚本跳转、表单、重定向：登录链路（zcode.z.ai → chat.z.ai/api/oauth/authorize → chat.z.ai/auth → 回调）全在这里
        let script = [
            "https://chat.z.ai/api/oauth/authorize?client_id=x&redirect_uri=y",
            "https://chat.z.ai/auth?client_id=x",
            "https://accounts.example-sso.com/oauth?x=1",
            "https://zcode.z.ai/remote/v4?code=1&state=2",
            "https://zcode.z.ai/cn/share/callback?code=1",
            "https://zcode.z.ai/docs",
            "https://discord.gg/abc",
            "https://open.bigmodel.cn/usercenter",
        ]
        for string in script {
            XCTAssertEqual(RemoteLink.decide(url: url(string), isUserInitiated: false, isOnAppPage: true), .allow, string)
            XCTAssertEqual(RemoteLink.decide(url: url(string), isUserInitiated: false, isOnAppPage: false), .allow, string)
        }
    }

    func testLinksClickedOutsideTheAppPageStayInWebView() {
        // 正停在登录授权页：哪怕用户点的是普通链接也不能跳出去，否则登录态回不来
        let clicked = [
            "https://accounts.google.com/o/oauth2/auth?client_id=x",
            "https://chat.z.ai/",
            "https://zcode.z.ai/docs",
            "https://discord.gg/abc",
        ]
        for string in clicked {
            XCTAssertEqual(RemoteLink.decide(url: url(string), isUserInitiated: true, isOnAppPage: false), .allow, string)
        }
        // 目标是应用页面时自然也留在应用内
        XCTAssertEqual(RemoteLink.decide(url: url(deviceLink), isUserInitiated: true, isOnAppPage: false), .allow)
    }

    func testNonHTTPLinks() {
        // 电话、邮件、第三方 App：用户发起才交给系统，脚本发起的一律丢弃
        XCTAssertEqual(RemoteLink.decide(url: url("mailto:a@b.c"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("tel:10086"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("weixin://dl/chat"), isUserInitiated: true, isOnAppPage: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("weixin://dl/chat"), isUserInitiated: true, isOnAppPage: false), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("weixin://dl/chat"), isUserInitiated: false, isOnAppPage: true), .cancel)

        // 页面内部用的伪协议
        for string in ["about:blank", "blob:https://zcode.z.ai/1234", "data:text/plain,hi"] {
            XCTAssertEqual(RemoteLink.decide(url: url(string), isUserInitiated: true, isOnAppPage: true), .allow, string)
            XCTAssertEqual(RemoteLink.decide(url: url(string), isUserInitiated: false, isOnAppPage: false), .allow, string)
        }
    }

    // MARK: - PageTheme

    func testPageThemeMapsThePagesStorageValue() {
        // 页面缺省就是 zai-dark；键不存在（nil）也按深色算
        XCTAssertTrue(PageTheme.isDark(preference: nil, systemIsDark: false))
        XCTAssertTrue(PageTheme.isDark(preference: "zai-dark", systemIsDark: false))
        XCTAssertTrue(PageTheme.isDark(preference: "dark", systemIsDark: false))
        XCTAssertFalse(PageTheme.isDark(preference: "zai-light", systemIsDark: true))
        XCTAssertFalse(PageTheme.isDark(preference: "light", systemIsDark: true))
        // system 跟随系统外观
        XCTAssertTrue(PageTheme.isDark(preference: "system", systemIsDark: true))
        XCTAssertFalse(PageTheme.isDark(preference: "system", systemIsDark: false))
        // 不认识的值按页面缺省处理
        XCTAssertTrue(PageTheme.isDark(preference: "whatever", systemIsDark: false))
        XCTAssertEqual(PageTheme.storageKey, "zcode-theme")
    }
}
