import UIKit
import WebKit
import ZCodeRemoteCore

/// 接收 WKWebView 的导航 / UI / 下载回调，把结果转交给 `RemoteWebModel`。
///
/// 这里决定“哪些导航留在应用内”：
/// - 登录链路的跨域跳转（zcode.z.ai → chat.z.ai → 回调）必须留在 WKWebView 内才能拿回登录态；
/// - 页面里 `window.open` 出去的外链（文档、社区等）交给 Safari；
/// - WKWebView 展示不了的类型转为下载，完成后弹系统分享面板（“存储到文件 / AirDrop”）。
final class WebNavigationDelegate: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    weak var model: RemoteWebModel?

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
        // targetFrame == nil 是页面 window.open 出来的：视作用户主动点开的外链
        let isPopup = navigationAction.targetFrame == nil
        let isUserInitiated = navigationAction.navigationType == .linkActivated || isPopup

        switch RemoteLink.decide(url: url, isUserInitiated: isUserInitiated) {
        case .allow:
            decisionHandler(.allow)
        case .openExternally:
            decisionHandler(.cancel)
            UIApplication.shared.open(url)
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
        // 页面里的外链全是 window.open(url, '_blank', 'noopener')：不开新窗口，
        // 交给当前 webview 重新发起，让它走一遍上面的导航决策。
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    // WKWebView 不会自己弹 JS 对话框，不实现下面三个页面的 alert / confirm / prompt 会静默失败。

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

    func download(_ download: WKDownload,
                  decidePolicyUsingHTTPCookieStore cookieStore: WKHTTPCookieStore,
                  completionHandler: @escaping (WKDownload.CookiePolicy) -> Void) {
        completionHandler(.allow)
    }

    func download(_ download: WKDownload,
                  decidePolicyForHTTPRedirect response: HTTPURLResponse,
                  newRequest request: URLRequest,
                  decisionHandler: @escaping (WKDownload.RedirectPolicy) -> Void) {
        decisionHandler(.allow)
    }

    func download(_ download: WKDownload,
                  decideDestinationForSuggestedFilename suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        completionHandler(DownloadStore.destination(for: suggestedFilename))
    }

    func download(_ download: WKDownload, didFinishDownloadingTo destinationURL: URL) {
        // 系统在这个方法返回后就会删掉文件，先挪到自己的目录
        do {
            let kept = try DownloadStore.keep(destinationURL)
            model?.downloadDidFinish(kept)
        } catch {
            model?.downloadDidFail(error)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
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

    /// WebKit 写入用的目标路径（带 UUID，避免同名冲突）。
    static func destination(for suggestedFilename: String) -> URL {
        directory.appendingPathComponent("\(UUID().uuidString)-\(safeName(suggestedFilename))")
    }

    /// 把下好的文件改成干净的名字留下。
    static func keep(_ downloaded: URL) throws -> URL {
        let name = safeName(downloaded.lastPathComponent)
        let target = directory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: downloaded, to: target)
        return target
    }

    /// 启动时清掉上次遗留的下载。
    static func purge() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ZCodeRemoteDownloads", isDirectory: true)
        try? FileManager.default.removeItem(at: url)
    }

    private static func safeName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        var cleaned = name.components(separatedBy: invalid).joined(separator: "_")
        if let dash = cleaned.range(of: "^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}-", options: .regularExpression) {
            cleaned.removeSubrange(dash)
        }
        cleaned = String(cleaned.prefix(120))
        return cleaned.isEmpty ? "Download" : cleaned
    }
}
