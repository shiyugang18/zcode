import SwiftUI

struct LockScreenView: View {
    @ObservedObject var lock: AppLockController

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                Text(tr("ZCode Remote 已锁定", "ZCode Remote is locked"))
                    .font(.title3.weight(.semibold))
                Text(tr("使用\(lock.biometryDescription)或密码继续",
                        "Continue with \(lock.biometryDescription) or your passcode"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if let failureMessage = lock.failureMessage {
                    Text(failureMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                if lock.isAuthenticating {
                    ProgressView()
                } else {
                    Button(tr("解锁", "Unlock")) {
                        lock.authenticate()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(32)
        }
        .task {
            lock.authenticate()
        }
    }
}
