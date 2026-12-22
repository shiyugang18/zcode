import UIKit
import WebKit
import ZCodeRemoteCore

/// 接收 WKWebView 的导航 / UI / 下载回调，把结果转交给 `RemoteWebModel`。
///
/// 这里决定“哪些导航留在应用内”：
/// - 登录链路的跨域跳转（zcode.z.ai → chat.z.ai → 回调）必须留在 WKWebView 内才能拿回登录态；
/// - 在应用页面里用户点开的外链（文档、社区等）离开当前页面，交给应用内浏览器；
/// - WKWebView 展示不了的类型转为下载，完成后弹系统分享面板（“存储到文件 / AirDrop”）。
///
/// 代理方法的签名都已对照 Apple 官方文档核对过：签名写错不会报编译错，方法只会永远不被调用。
final class WebNavigationDelegate: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    weak var model: RemoteWebModel?

    /// 每个 WKDownload 的落盘路径：决定保存位置时记下，完成时取回（完成回调不带文件地址）。
    private var destinations: [ObjectIdentifier: URL] = [:]

    /// 外链的去向交给模型决定：http(s) 走应用内浏览器，其它协议交给系统。
    private func openExternally(_ url: URL) {
        if let model {
            model.openExternal(url)
        } else {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        // 子框架（验证码、内嵌预览等）永远留在应用内
        guard navigationAction.targetFrame?.isMainFrame ?? true else {
            decisionHandler(.allow)
            return
        }
        // 兜底：正常情况下弹窗都在 createWebViewWith 里处理掉了，不会走到这里
        let isPopup = navigationAction.targetFrame == nil
        let isUserInitiated = navigationAction.navigationType == .linkActivated || isPopup
        let isOnAppPage = RemoteLink.isAppPage(webView.url)

        let decision = RemoteLink.decide(url: url, isUserInitiated: isUserInitiated, isOnAppPage: isOnAppPage)
        logNavigation(decision, url: url, kind: Self.describe(navigationAction.navigationType), onAppPage: isOnAppPage)

        switch decision {
        case .allow:
            decisionHandler(.allow)
        case .openExternally:
            decisionHandler(.cancel)
            openExternally(url)
        case .cancel:
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        model?.navigationDidStart()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        model?.navigationDidCommit()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        model?.navigationDidFinish()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        model?.navigationDidFail(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        model?.navigationDidFail(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        model?.contentProcessDidTerminate()
    }

    // MARK: - WKUIDelegate

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        // 页面里的外链全是 window.open(url, '_blank', 'noopener')：不开新窗口，在这里直接决定去向。
        //
        // 必须在这里判“用户发起”，不能改成 webView.load(request) 再走 decidePolicyFor：
        // 重新发起的请求 navigationType 是 .other，会被当成脚本跳转而留在应用内。
        //
        // window.open() 不带参数、之后再赋值 location 的写法（bundle 里终端链接就是这么做的）
        // 首个请求是 about:blank：直接忽略。载入主视图会让整个应用白屏。
        guard let url = navigationAction.request.url, url.scheme != "about" else { return nil }

        let isOnAppPage = RemoteLink.isAppPage(webView.url)
        let decision = RemoteLink.decide(url: url, isUserInitiated: true, isOnAppPage: isOnAppPage)
        logNavigation(decision, url: url, kind: "弹窗", onAppPage: isOnAppPage)

        switch decision {
        case .allow:
            webView.load(navigationAction.request)
        case .openExternally:
            openExternally(url)
        case .cancel:
            break
        }
        return nil
    }

    /// 把导航决策记进诊断日志：排查“链接为什么跳出去了 / 为什么没跳”时看这里。
    private func logNavigation(_ decision: RemoteLink.NavigationDecision,
                               url: URL,
                               kind: String,
                               onAppPage: Bool) {
        let outcome: String
        switch decision {
        case .allow: outcome = "留在应用内"
        case .openExternally: outcome = "离开页面打开"
        case .cancel: outcome = "丢弃"
        }
        model?.log("导航 \(outcome) [\(kind)] \(Diagnostics.describe(url))（当前\(onAppPage ? "在" : "不在")应用页面）")
    }

    private static func describe(_ type: WKNavigationType) -> String {
        switch type {
        case .linkActivated: return "点击链接"
        case .formSubmitted: return "表单提交"
        case .formResubmitted: return "表单重提"
        case .backForward: return "前进后退"
        case .reload: return "重新加载"
        case .other: return "脚本跳转"
        @unknown default: return "其它"
        }
    }

    // WKWebView 不会自己弹 JS 对话框，不实现下面三个，页面的 alert / confirm / prompt 会静默失败。

    func webView(_ webView: WKWebView,
                 runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        UIAlertController.present(title: nil, message: message, actions: [
            .normal(tr("好", "OK")) { _ in completionHandler() },
        ])
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        UIAlertController.present(title: nil, message: message, actions: [
            .cancel(tr("取消", "Cancel")) { _ in completionHandler(false) },
            .normal(tr("好", "OK")) { _ in completionHandler(true) },
        ])
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        UIAlertController.present(title: nil, message: prompt, actions: [
            .cancel(tr("取消", "Cancel")) { _ in completionHandler(nil) },
            .normal(tr("好", "OK")) { alert in completionHandler(alert.textFields?.first?.text) },
        ], initialText: defaultText)
    }

    // MARK: - WKDownloadDelegate

    /// 必选。系统会把文件直接写到这个路径，完成后原地保留，不会自动清理。
    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let destination = DownloadStore.stagingDestination(for: suggestedFilename)
        destinations[ObjectIdentifier(download)] = destination
        completionHandler(destination)
    }

    func download(_ download: WKDownload,
                  willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest,
                  decisionHandler: @escaping (WKDownload.RedirectPolicy) -> Void) {
        decisionHandler(.allow)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let staged = destinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
        do {
            let kept = try DownloadStore.finalize(staged)
            model?.downloadDidFinish(kept)
        } catch {
            model?.downloadDidFail(error)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let staged = destinations.removeValue(forKey: ObjectIdentifier(download)) {
            try? FileManager.default.removeItem(at: staged)
        }
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled else {
            model?.downloadDidFail(error)
            return
        }
    }
}

/// 下载文件的落脚点：应用的临时目录，系统会在合适的时候清理。
enum DownloadStore {
    static var directory: URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZCodeRemoteDownloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// WebKit 写入用的路径：带 UUID 前缀，避免同名文件互相覆盖。
    static func stagingDestination(for suggestedFilename: String) -> URL {
        directory.appendingPathComponent("\(UUID().uuidString)-\(safeName(suggestedFilename))")
    }

    /// 把带前缀的文件改成干净的名字留下；同名旧文件直接覆盖。
    static func finalize(_ staged: URL) throws -> URL {
        let target = directory.appendingPathComponent(safeName(strippingUUIDPrefix(from: staged.lastPathComponent)))
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: staged, to: target)
        return target
    }

    /// 启动时清掉上次遗留的下载。
    static func purge() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZCodeRemoteDownloads", isDirectory: true)
        try? FileManager.default.removeItem(at: url)
    }

    private static let uuidPrefix = try! NSRegularExpression(pattern: "^[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}-")

    private static func strippingUUIDPrefix(from name: String) -> String {
        let range = NSRange(name.startIndex..., in: name)
        guard let match = uuidPrefix.firstMatch(in: name, range: range), let found = Range(match.range, in: name) else {
            return name
        }
        return String(name[found.upperBound...])
    }

    private static func safeName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = String(name.components(separatedBy: invalid).joined(separator: "_").prefix(120))
        return cleaned.isEmpty ? "Download" : cleaned
    }
}
