import SwiftUI
import UIKit
import ZCodeRemoteCore

/// 1:1 还原 Zcode Mobile 的居中深色磨砂「连接设置」浮层卡片：
/// 标题 + 副标题 + 右上角圆形扫码快捷按钮 + 4 个深色图标输入框（名称 / 链接 / 用户名 / 密码）+ 底部渐变「保存并打开」。
struct ConnectionSettingsModal: View {
    @ObservedObject var settings: AppSettings
    let initialURLString: String
    let isConnected: Bool
    let onScan: () -> Void
    let onConnect: (URL) -> Void
    let onDisconnect: () -> Void
    let onOpenAppSettings: () -> Void
    let onDismiss: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var nameText = ""
    @State private var linkText = ""
    @State private var usernameText = ""
    @State private var passwordText = ""
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            // 暗化磨砂遮罩，点击卡片外部即可关闭
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 16) {
                card
                footerLinks
            }
            .frame(maxWidth: horizontalSizeClass == .regular ? 460 : .infinity)
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 22)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            nameText = settings.connectionName
            linkText = initialURLString
            usernameText = settings.connectionUsername
            passwordText = settings.connectionPassword
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            VStack(spacing: 12) {
                inputRow(systemImage: "sparkles") {
                    TextField(
                        "",
                        text: $nameText,
                        prompt: Text(tr("我的 ZCode", "My ZCode")).foregroundColor(Theme.textSecondary)
                    )
                    .foregroundStyle(.white)
                }

                inputRow(systemImage: "link") {
                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $linkText,
                            prompt: Text(tr("ZCode 连接链接", "ZCode connection link"))
                                .foregroundColor(Theme.textSecondary)
                        )
                        .foregroundStyle(.white)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .onChange(of: linkText) { _ in errorMessage = nil }

                        if linkText.isEmpty {
                            Button {
                                if let pasted = UIPasteboard.general.string {
                                    linkText = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                                    errorMessage = nil
                                }
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tr("粘贴", "Paste"))
                        }
                    }
                }

                inputRow(systemImage: "person") {
                    TextField(
                        "",
                        text: $usernameText,
                        prompt: Text(tr("用户名 (通常不需要)", "Username (usually not needed)"))
                            .foregroundColor(Theme.textSecondary)
                    )
                    .foregroundStyle(.white)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                }

                inputRow(systemImage: "key") {
                    SecureField(
                        "",
                        text: $passwordText,
                        prompt: Text(tr("密码 (通常不需要)", "Password (usually not needed)"))
                            .foregroundColor(Theme.textSecondary)
                    )
                    .foregroundStyle(.white)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: saveAndOpen) {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                    Text(tr("保存并打开", "Save & Open"))
                }
            }
            .buttonStyle(ModalPrimaryButtonStyle())
            .padding(.top, 2)
        }
        .padding(20)
        .background(
            Theme.modalSurface,
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Theme.modalBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 28, y: 12)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("连接设置", "Connection Settings"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text(tr("也可以直接重新扫描电脑端 ZCode 的二维码",
                        "You can also rescan the QR code from desktop ZCode"))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer(minLength: 8)

            Button {
                Haptics.tap()
                onDismiss()
                onScan()
            } label: {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.09), in: Circle())
                    .overlay(
                        Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("扫码连接", "Scan QR Code"))
        }
        .padding(.bottom, 2)
    }

    private func inputRow<Content: View>(
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.fieldIconCyan)
                .frame(width: 20, alignment: .center)

            content()
                .font(.system(size: 15, weight: .regular))
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(
            Theme.modalFieldFill,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.modalFieldBorder, lineWidth: 1)
        )
    }

    private var footerLinks: some View {
        HStack(spacing: 14) {
            Button {
                Haptics.tap()
                onDismiss()
                onOpenAppSettings()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "gearshape")
                    Text(tr("应用偏好与诊断", "App Preferences & Diagnostics"))
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.06), in: Capsule())
            }
            .buttonStyle(.plain)

            if isConnected {
                Button {
                    Haptics.tap()
                    onDismiss()
                    onDisconnect()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                        Text(tr("断开连接", "Disconnect"))
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.red.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.06), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func saveAndOpen() {
        let trimmedName = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.connectionName = trimmedName.isEmpty ? tr("我的 ZCode", "My ZCode") : trimmedName
        settings.connectionUsername = usernameText.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.connectionPassword = passwordText

        let trimmedLink = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedLink.isEmpty {
            if let existing = settings.lastRemoteURL ?? settings.recentConnections.first?.url,
               RemoteLink.DeviceLink(url: existing) != nil {
                Haptics.success()
                onDismiss()
                onConnect(existing)
            } else {
                Haptics.error()
                errorMessage = tr(
                    "请先粘贴电脑端 ZCode 的远控链接，或点击右上角图标扫码连接。",
                    "Paste a ZCode desktop remote link, or tap the QR button above to scan."
                )
            }
            return
        }

        if let url = RemoteLink.normalize(trimmedLink) {
            Haptics.success()
            onDismiss()
            onConnect(url)
        } else {
            Haptics.error()
            errorMessage = tr(
                "请输入有效的 ZCode 远控链接（如 https://zcode.z.ai/remote/v4?sid=...），或留空打开设备列表。",
                "Enter a valid ZCode remote link (e.g. https://zcode.z.ai/remote/v4?sid=...) or leave blank to open the device list."
            )
        }
    }
}
