import SwiftUI

/// 全屏模式下的悬浮控件：贴在右侧边缘的一个淡色小按钮，点开是常用操作。
///
/// 位置和形态参考同类 App 的做法——不占一整条工具栏，但刷新、返回、扫码、恢复工具栏都触手可及。
struct FloatingControls: View {
    @ObservedObject var web: RemoteWebModel
    @ObservedObject var settings: AppSettings
    let onScan: () -> Void

    var body: some View {
        Menu {
            Button {
                settings.isToolbarHidden = false
            } label: {
                Label(tr("显示工具栏", "Show Toolbar"), systemImage: "rectangle.topthird.inset.filled")
            }
            if web.shouldShowBackButton {
                Button {
                    web.goBack()
                } label: {
                    Label(tr("返回", "Back"), systemImage: "chevron.left")
                }
            }
            Button {
                web.reload()
            } label: {
                Label(tr("刷新", "Reload"), systemImage: "arrow.clockwise")
            }
            Button(action: onScan) {
                Label(tr("扫码连接", "Scan QR Code"), systemImage: "qrcode.viewfinder")
            }
            Button {
                web.sheet = .settings
            } label: {
                Label(tr("设置", "Settings"), systemImage: "gearshape")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(.ultraThinMaterial, in: Circle())
                .opacity(0.55)
        }
        .accessibilityLabel(tr("更多操作", "More Actions"))
    }
}
