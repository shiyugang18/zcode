import SwiftUI

/// 顶部常驻工具栏：当前设备名 + 刷新 / 扫码 / 更多。
struct MainToolbar: View {
    @ObservedObject var web: RemoteWebModel
    @ObservedObject var settings: AppSettings
    let onScan: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("ZCode 远程", "ZCode Remote"))
                    .font(.headline)
                Text(web.deviceName ?? tr("选择设备", "Choose a device"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)

            if web.shouldShowBackButton {
                Button {
                    web.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(tr("返回", "Back"))
            }

            Button {
                web.reload()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .accessibilityLabel(tr("刷新", "Reload"))

            Button(action: onScan) {
                Image(systemName: "qrcode.viewfinder")
            }
            .accessibilityLabel(tr("扫码连接", "Scan QR code"))

            Menu {
                menu
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel(tr("更多", "More"))
        }
        .font(.system(size: 18, weight: .medium))
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(Color(uiColor: .systemBackground))
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                if web.phase == .loading {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(proxy.size.width * web.progress, 4))
                    }
                    .frame(height: 2)
                }
                Divider()
            }
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button {
            web.openDeviceList()
        } label: {
            Label(tr("切换设备", "Switch Device"), systemImage: "desktopcomputer")
        }
        Button {
            web.openInSafari()
        } label: {
            Label(tr("在 Safari 中打开", "Open in Safari"), systemImage: "safari")
        }
        Button {
            web.copyLink()
        } label: {
            Label(tr("复制链接", "Copy Link"), systemImage: "doc.on.doc")
        }
        Button {
            web.shareLink()
        } label: {
            Label(tr("分享链接", "Share Link"), systemImage: "square.and.arrow.up")
        }
        Divider()
        Toggle(isOn: $settings.isToolbarHidden) {
            Label(tr("全屏模式", "Full Screen"), systemImage: "arrow.up.left.and.arrow.down.right")
        }
        Button(action: onSettings) {
            Label(tr("设置", "Settings"), systemImage: "gearshape")
        }
    }
}
