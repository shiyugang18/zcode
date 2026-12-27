import PhotosUI
import SwiftUI
import ZCodeRemoteCore

/// 1:1 还原 Zcode Mobile 的未连接工作区首页：
/// 左侧竖向导航条（顶部 Z 徽章 + 底部连接设置滑块按钮）+ 右侧工作区主画布（顶栏 / 任务子栏 / 居中二维码主视觉 / 快捷重连 / 底部停靠栏）。
struct WorkspaceConnectView: View {
    @ObservedObject var settings: AppSettings
    let onScan: () -> Void
    let onOpenConnectionSettings: () -> Void
    let onConnect: (URL) -> Void
    let onStatusMessage: (String) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isDecodingPhoto = false

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }
    private var railWidth: CGFloat { isRegularWidth ? 58 : 54 }

    var body: some View {
        ZStack {
            AmbientBackground()

            HStack(spacing: 0) {
                leftRail
                mainPane
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: selectedPhoto) { item in
            importPhoto(item)
        }
    }

    // MARK: - 左侧窄边栏

    private var leftRail: some View {
        VStack(spacing: 0) {
            BrandTile(size: 36)
                .padding(.top, 10)

            Spacer(minLength: 0)

            Button {
                Haptics.tap()
                onOpenConnectionSettings()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 36, height: 36)
                    .background(
                        Theme.secondaryFillDark,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Theme.controlBorder, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("连接设置", "Connection Settings"))
            .padding(.bottom, 14)
        }
        .frame(width: railWidth)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.24), ignoresSafeAreaEdges: [.top, .bottom])
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1)
                .ignoresSafeArea(edges: [.top, .bottom])
        }
    }

    // MARK: - 右侧工作区主面板

    private var mainPane: some View {
        VStack(spacing: 0) {
            topHeader
            tasksSubheader
            heroCenter
            bottomDock
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var topHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("工作区", "Workspace"))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                Text(AppIdentity.name)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)
        }
    }

    private var tasksSubheader: some View {
        HStack(spacing: 6) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
            Text(tr("任务", "Tasks"))
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private var heroCenter: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)

            HeroTile(systemImage: "qrcode.viewfinder", size: 64)

            Text(tr("扫描二维码连接", "Connect to a workspace"))
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.top, 18)

            Text(tr("打开电脑端 ZCode 的移动端远程控制，然后扫描二维码",
                    "Open Remote Control in desktop ZCode, then scan the QR code."))
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .padding(.horizontal, 18)

            HStack(spacing: 6) {
                Image(systemName: "qrcode")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.skyLink)
                Text(tr("当前官方 ZCode 需要扫描移动端远程控制二维码",
                        "Official ZCode requires scanning the mobile remote-control QR code."))
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 10)
            .padding(.horizontal, 18)

            Menu {
                ForEach(AppLanguage.allCases) { option in
                    Button {
                        settings.language = option
                    } label: {
                        if settings.language == option {
                            Label(option.displayName, systemImage: "checkmark")
                        } else {
                            Text(option.displayName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "globe")
                        .font(.system(size: 13, weight: .medium))
                    Text("Language / 语言")
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(Theme.skyLink)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)

            if !settings.recentConnections.isEmpty {
                quickReconnectSection
                    .padding(.top, 18)
                    .padding(.horizontal, 16)
            }

            if isDecodingPhoto {
                ProgressView()
                    .tint(.white)
                    .padding(.top, 10)
            }

            Spacer(minLength: 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 已扫码配对过的设备：保留在首页提供一键快捷进入
    private var quickReconnectSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.cyan)
                Text(tr("快捷进入", "Quick Reconnect"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 4)

            VStack(spacing: 8) {
                ForEach(settings.recentConnections.prefix(3)) { item in
                    quickReconnectRow(item)
                }
            }
        }
        .frame(maxWidth: isRegularWidth ? 440 : .infinity)
    }

    private func quickReconnectRow(_ item: SavedConnection) -> some View {
        HStack(spacing: 10) {
            Button {
                guard let url = item.url else { return }
                Haptics.tap()
                onConnect(url)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.cyan)
                        .frame(width: 34, height: 34)
                        .background(Theme.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.displayTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(tr("轻点快捷进入上次工作区", "Tap to resume this workspace"))
                            .font(.system(size: 11.5, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Theme.skyLink)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Haptics.tap()
                withAnimation(.easeOut(duration: 0.18)) {
                    settings.removeRecentConnection(item)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.05), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("移除记录", "Remove saved connection"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.inputDark.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.controlBorder, lineWidth: 1)
        )
    }

    private var bottomDock: some View {
        ActionDock {
            // 模拟提问输入条（对齐截图「连接后向 ZCode 提问...」+ 右侧发送圆钮）
            Button {
                Haptics.tap()
                if let latest = settings.recentConnections.first?.url {
                    onConnect(latest)
                } else {
                    onOpenConnectionSettings()
                }
            } label: {
                HStack(spacing: 10) {
                    Text(tr("连接后向 ZCode 提问...", "Ask ZCode after connecting..."))
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .padding(.leading, 16)
                .padding(.trailing, 9)
                .frame(height: 50)
                .background(
                    Theme.inputDark,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Theme.controlBorder, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            // 主操作行：左「扫描二维码连接」（青蓝渐变），右「相册导入」（深灰描边蓝字）
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    onScan()
                } label: {
                    ActionLabel(
                        title: tr("扫描二维码连接", "Scan QR code to connect"),
                        systemImage: "qrcode.viewfinder"
                    )
                }
                .buttonStyle(PrimaryActionButtonStyle())

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    ActionLabel(
                        title: tr("相册导入", "Import from Photos"),
                        systemImage: "photo.on.rectangle",
                        iconTint: Theme.skyLink
                    )
                }
                .buttonStyle(SecondaryActionButtonStyle(expands: false, foreground: Theme.skyLink))
                .fixedSize(horizontal: isRegularWidth, vertical: false)
                .disabled(isDecodingPhoto)
            }

            DockFootnote(
                text: tr("第三方移动连接工具 · 需配合桌面端 ZCode 使用",
                         "Third-party mobile client · Requires desktop ZCode")
            )
        }
    }

    // MARK: - 相册二维码识别

    private func importPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        isDecodingPhoto = true
        Task { @MainActor in
            let data = try? await item.loadTransferable(type: Data.self)
            var code: String?
            if let data {
                code = await QRDecoder.decode(data)
            }
            isDecodingPhoto = false
            selectedPhoto = nil
            if let code, let url = RemoteLink.normalize(code) {
                Haptics.success()
                onConnect(url)
            } else if code != nil {
                Haptics.error()
                onStatusMessage(
                    tr("这不是 ZCode 远控二维码，请在电脑端重新打开「远程控制」。",
                       "That isn't a ZCode remote-control code. Reopen Remote Control on your desktop.")
                )
            } else {
                Haptics.error()
                onStatusMessage(
                    tr("这张照片里没有识别到二维码，换一张试试。",
                       "No QR code was found in that photo. Try another one.")
                )
            }
        }
    }
}
