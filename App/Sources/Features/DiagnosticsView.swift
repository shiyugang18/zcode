import SwiftUI
import UIKit

/// 原生壳这一侧的事件记录。真机上登录走不通、键盘出问题、链接跳错了的时候，
/// 把这里的内容复制出来就能看到当时发生过什么。
struct DiagnosticsView: View {
    @ObservedObject var web: RemoteWebModel

    var body: some View {
        ScrollView {
            Text(web.diagnosticText)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(tr("诊断信息", "Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(tr("复制", "Copy")) {
                    UIPasteboard.general.string = web.diagnosticText
                }
            }
        }
    }
}
