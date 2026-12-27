import SwiftUI

/// 已连接工作区的顶部工具栏：对齐 Zcode Mobile 的青蓝 Z 徽章 +「工作区 / Zcode Mobile」标题 + 轻量无框图标操作。
struct MainToolbar: View {
    @ObservedObject var web: RemoteWebModel
    @ObservedObject var settings: AppSettings
    let onScan: () -> Void
    let onConnectionSettings: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            BrandTile(size: 30)

            VStack(alignment: .leading, spacing: 1) {
                Text(tr("工作区", "Workspace"))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(web.isDarkTheme ? .white : .primary)
                    .lineLimit(1)
                Text(AppIdentity.name)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(web.isDarkTheme ? Theme.textSecondary : .secondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                if web.shouldShowBackButton {
                    toolbarButton(tr("返回", "Back"), "chevron.left") { web.goBack() }
                }
                toolbarButton(tr("刷新", "Reload"), "arrow.clockwise") { web.reload() }
                toolbarButton(tr("扫码连接", "Scan QR Code"), "qrcode.viewfinder", action: onScan)
                toolbarButton(tr("连接设置", "Connection Settings"), "slider.horizontal.3", action: onConnectionSettings)

                Menu {
                    menu
                } label: {
                    toolbarSymbol("ellipsis")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("更多", "More"))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(height: 48)
        .background(Color(uiColor: web.isDarkTheme ? .remoteDarkBackground : .remoteLightBackground))
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                if web.phase == .loading {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: max(proxy.size.width * web.progress, 4))
                    }
                    .frame(height: 2)
                }
                Rectangle()
                    .fill(web.isDarkTheme ? Theme.hairline : Color.black.opacity(0.08))
                    .frame(height: 0.5)
            }
        }
    }

    private func toolbarSymbol(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15.5, weight: .medium))
            .foregroundStyle(web.isDarkTheme ? Color.white.opacity(0.86) : Color.primary.opacity(0.86))
            .frame(width: 34, height: 34)
            .background(
                (web.isDarkTheme ? Color.white.opacity(0.06) : Color.black.opacity(0.04)),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .contentShape(Rectangle())
    }

    private func toolbarButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            toolbarSymbol(symbol)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var menu: some View {
        Button {
            web.toggleSidebar()
        } label: {
            Label(tr("会话列表", "Conversations"), systemImage: "sidebar.left")
        }
        Button(action: onConnectionSettings) {
            Label(tr("连接设置", "Connection Settings"), systemImage: "slider.horizontal.3")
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
        Button {
            settings.showTopToolbar = false
        } label: {
            Label(tr("切换悬浮控制", "Use Floating Controls"), systemImage: "arrow.up.left.and.arrow.down.right")
        }
        Button(action: onSettings) {
            Label(tr("应用偏好设置", "App Preferences"), systemImage: "gearshape")
        }
        Divider()
        Button(role: .destructive) {
            web.disconnect()
        } label: {
            Label(tr("断开连接", "Disconnect"), systemImage: "rectangle.portrait.and.arrow.right")
        }
    }
}
