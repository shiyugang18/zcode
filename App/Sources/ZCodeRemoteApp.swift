import SwiftUI

@main
struct ZCodeRemoteApp: App {
    @StateObject private var appModel = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(
                settings: appModel.settings,
                web: appModel.web,
                lock: appModel.lock,
                network: appModel.network
            )
            .onOpenURL { url in
                appModel.handleDeepLink(url)
            }
        }
        .onChange(of: scenePhase) { phase in
            appModel.sceneDidChange(phase)
        }
    }
}
