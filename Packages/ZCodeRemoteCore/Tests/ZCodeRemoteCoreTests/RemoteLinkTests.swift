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

    // MARK: - isRemotePage

    func testIsRemotePage() {
        XCTAssertTrue(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v4")))
        XCTAssertTrue(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v4?sid=d_X")))
        XCTAssertTrue(RemoteLink.isRemotePage(url("https://ZCODE.Z.AI/remote/v4/")))
        XCTAssertTrue(RemoteLink.isRemotePage(url("http://localhost:3000/remote/v4?sid=d_X")))
        XCTAssertFalse(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v3")))
        XCTAssertFalse(RemoteLink.isRemotePage(url("https://zcode.z.ai/remote/v4/extra")))
        XCTAssertFalse(RemoteLink.isRemotePage(url("https://chat.z.ai/remote/v4")))
    }

    // MARK: - decide

    func testAppPagesStayInWebView() {
        XCTAssertEqual(RemoteLink.decide(url: url(deviceLink), isUserInitiated: true), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("https://chat.z.ai/oauth/authorize?x=1"), isUserInitiated: true), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/remote/v4?code=1&state=2"), isUserInitiated: false), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/cn/share/callback?code=1"), isUserInitiated: false), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("https://open.bigmodel.cn/usercenter"), isUserInitiated: true), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("https://docs.z.ai/devpack/overview"), isUserInitiated: true), .allow)
    }

    func testMarketingPagesOpenInSafariOnlyWhenUserInitiated() {
        let docs = url("https://zcode.z.ai/docs")
        XCTAssertEqual(RemoteLink.decide(url: docs, isUserInitiated: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: docs, isUserInitiated: false), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/"), isUserInitiated: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("https://zcode.z.ai/terms"), isUserInitiated: true), .openExternally)
    }

    func testScriptedCrossOriginRedirectsStayInWebView() {
        // 登录链路可能经过任意第三方域名：脚本发起的跳转必须留在应用内
        let redirect = url("https://login.example-sso.com/oauth?x=1")
        XCTAssertEqual(RemoteLink.decide(url: redirect, isUserInitiated: false), .allow)
        XCTAssertEqual(RemoteLink.decide(url: redirect, isUserInitiated: true), .openExternally)
    }

    func testNonHTTPLinks() {
        XCTAssertEqual(RemoteLink.decide(url: url("https://discord.gg/abc"), isUserInitiated: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("mailto:a@b.c"), isUserInitiated: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("tel:10086"), isUserInitiated: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("weixin://dl/chat"), isUserInitiated: true), .openExternally)
        XCTAssertEqual(RemoteLink.decide(url: url("weixin://dl/chat"), isUserInitiated: false), .cancel)
        XCTAssertEqual(RemoteLink.decide(url: url("about:blank"), isUserInitiated: true), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("blob:https://zcode.z.ai/1234"), isUserInitiated: false), .allow)
        XCTAssertEqual(RemoteLink.decide(url: url("data:text/plain,hi"), isUserInitiated: false), .allow)
    }
}
