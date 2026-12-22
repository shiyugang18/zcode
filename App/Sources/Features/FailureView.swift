import SwiftUI

/// 首屏都加载不出来时（断网、服务不可达）的整页错误提示。
struct FailureView: View {
    let message: String
    let onRetry: () -> Void
    let onOpenInSafari: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(tr("无法加载远程控制页面", "Couldn't load the remote control page"))
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(tr("重试", "Retry"), action: onRetry)
                .buttonStyle(.borderedProminent)
            Button(tr("在 Safari 中打开", "Open in Safari"), action: onOpenInSafari)
                .buttonStyle(.bordered)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
