import SwiftUI

/// 首屏都加载不出来时（断网、服务不可达）的整页提示。
/// 支持一键重试、重新扫码或返回工作区连接页。
struct FailureView: View {
    let message: String
    let onRetry: () -> Void
    let onScan: () -> Void
    let onDisconnect: () -> Void
    let onOpenInSafari: () -> Void

    var body: some View {
        ZStack {
            AmbientBackground()

            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    HeroTile(systemImage: "wifi.exclamationmark")
                    Text(tr("无法加载工作区", "Couldn't load the workspace"))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)

                    Button(action: onDisconnect) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.uturn.backward")
                            Text(tr("返回连接页", "Back to Connect"))
                        }
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Theme.skyLink)
                        .padding(.top, 6)
                    }
                }
                .padding(.horizontal, 24)
                .frame(maxHeight: .infinity)

                ActionDock {
                    Button(action: onRetry) {
                        ActionLabel(title: tr("重试", "Retry"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                    HStack(spacing: 10) {
                        Button(action: onScan) {
                            ActionLabel(
                                title: tr("扫码连接", "Scan QR Code"),
                                systemImage: "qrcode.viewfinder",
                                iconTint: Theme.skyLink
                            )
                        }
                        .buttonStyle(SecondaryActionButtonStyle())

                        Button(action: onOpenInSafari) {
                            ActionLabel(
                                title: tr("用 Safari 打开", "Open in Safari"),
                                systemImage: "safari",
                                iconTint: Theme.skyLink
                            )
                        }
                        .buttonStyle(SecondaryActionButtonStyle())
                    }

                    DockFootnote(
                        text: tr("链接失效时，请在电脑端重新打开「远程控制」生成二维码后再扫。",
                                 "If the link has expired, reopen Remote Control on your desktop and scan again.")
                    )
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
