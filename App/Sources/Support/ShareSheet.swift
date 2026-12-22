import SwiftUI
import UIKit

/// 系统分享面板：下载好的文件在这里“存储到文件 / AirDrop”，链接在这里“加入书签 / 发给朋友”。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
