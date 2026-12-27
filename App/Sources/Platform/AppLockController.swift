import Foundation
import LocalAuthentication

/// 应用锁：退到后台后再回来，需要 Face ID / Touch ID / 密码才能继续。
///
/// 用的是 `.deviceOwnerAuthentication`（生物识别失败会自动回退到密码），
/// 这样不会有人因为多输错几次 Face ID 被永久锁在门外。
final class AppLockController: ObservableObject {
    @Published private(set) var isLocked = false
    @Published private(set) var isAuthenticating = false
    @Published private(set) var failureMessage: String?

    private var isArmed = false
    private var task: Task<Void, Never>?

    /// 设备是否设置了密码或生物识别；没有的话应用锁无从谈起。
    var isProtectionAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    var biometryDescription: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return tr("设备密码", "device passcode")
        }
    }

    /// 退到后台时“上膛”，下次回到前台才真正上锁。
    func sceneDidEnterBackground() {
        isArmed = true
    }

    func sceneDidBecomeActive() {
        guard isArmed, !isLocked else { return }
        isArmed = false
        isLocked = true
        authenticate()
    }

    func authenticate() {
        guard !isAuthenticating else { return }

        let context = LAContext()
        context.localizedCancelTitle = tr("取消", "Cancel")

        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // 没有设置密码：无法上锁，直接放行并提示
            isLocked = false
            failureMessage = tr("此设备未设置密码，无法启用应用锁。", "This device has no passcode, so App Lock can't be used.")
            return
        }

        isAuthenticating = true
        failureMessage = nil
        task = Task { [weak self] in
            let result: Result<Bool, Error>
            do {
                let success = try await context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: tr("解锁 \(AppIdentity.name)", "Unlock \(AppIdentity.name)")
                )
                result = .success(success)
            } catch {
                result = .failure(error)
            }
            guard let self else { return }
            await MainActor.run { self.finishAuthentication(result) }
        }
    }

    private func finishAuthentication(_ result: Result<Bool, Error>) {
        isAuthenticating = false
        switch result {
        case .success(true):
            isLocked = false
            failureMessage = nil
        case .success(false):
            failureMessage = tr("验证未通过，请重试。", "Authentication failed. Please try again.")
        case .failure(let error):
            failureMessage = error.localizedDescription
        }
    }
}
