import SwiftUI
import ZCodeRemoteCore

/// 应用的组装根：创建各个长生命周期的对象，并把场景生命周期分发给它们。
final class AppModel: ObservableObject {
    let settings: AppSettings
    let network: NetworkMonitor
    let lock: AppLockController
    let web: RemoteWebModel

    init() {
        settings = AppSettings()
        network = NetworkMonitor()
        lock = AppLockController()
        web = RemoteWebModel(settings: settings)
    }

    func sceneDidChange(_ phase: ScenePhase) {
        switch phase {
        case .background:
            web.sceneDidEnterBackground()
            if settings.biometricLockEnabled {
                lock.sceneDidEnterBackground()
            }
        case .active:
            lock.sceneDidBecomeActive()
            web.sceneDidBecomeActive()
        case .inactive:
            break
        default:
            break
        }
    }

    /// `zcode-remote://open?url=<encoded>`，或直接抛过来的 https 远控链接。
    func handleDeepLink(_ url: URL) {
        if let target = RemoteLink.normalize(url.absoluteString) {
            web.open(target)
            return
        }
        guard url.scheme == DefaultRemote.urlScheme,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let encoded = items.first(where: { $0.name == "url" })?.value,
              let target = RemoteLink.normalize(encoded)
        else { return }
        web.open(target)
    }
}
