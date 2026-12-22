import SwiftUI
import WebKit

/// 把模型持有的 WKWebView 交给 SwiftUI 布局。
///
/// 键盘避让不在这里处理：外层 RootView 对内容区 ignoresSafeArea(.keyboard)，
/// WKWebView 保留完整高度，由它自己把聚焦的输入框滚到键盘上方 —— 和 Safari 的行为一致。
struct RemoteWebView: UIViewRepresentable {
    let model: RemoteWebModel

    func makeUIView(context: Context) -> WKWebView {
        model.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
