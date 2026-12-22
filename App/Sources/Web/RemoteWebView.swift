import SwiftUI
import WebKit

/// 把模型持有的 WKWebView 交给 SwiftUI 布局。
///
/// 键盘弹出时 SwiftUI 收缩安全区，网页随之重新布局，输入框自然顶到键盘上方，
/// 所以这里不要 ignoresSafeArea(.keyboard)。
struct RemoteWebView: UIViewRepresentable {
    let model: RemoteWebModel

    func makeUIView(context: Context) -> WKWebView {
        model.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
