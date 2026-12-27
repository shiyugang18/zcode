import SwiftUI

struct LockScreenView: View {
    @ObservedObject var lock: AppLockController

    var body: some View {
        ZStack {
            AmbientBackground()

            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    HeroTile(systemImage: "lock.fill")
                    Text(tr("\(AppIdentity.name) 已锁定", "\(AppIdentity.name) is locked"))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.top, 8)
                    Text(tr("使用\(lock.biometryDescription)或密码继续",
                            "Continue with \(lock.biometryDescription) or your passcode"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)

                    if let failureMessage = lock.failureMessage {
                        Text(failureMessage)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 24)
                .frame(maxHeight: .infinity)

                ActionDock {
                    if lock.isAuthenticating {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity, minHeight: Theme.buttonHeight)
                    } else {
                        Button {
                            lock.authenticate()
                        } label: {
                            ActionLabel(title: tr("解锁", "Unlock"), systemImage: "lock.open")
                        }
                        .buttonStyle(PrimaryActionButtonStyle())
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            lock.authenticate()
        }
    }
}
