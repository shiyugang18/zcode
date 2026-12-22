import Foundation
import UIKit

/// 用户偏好与上次状态，全部落在 UserDefaults。
final class AppSettings: ObservableObject {
    private enum Keys {
        static let biometricLockEnabled = "biometricLockEnabled"
        static let keepScreenOn = "keepScreenOn"
        static let isToolbarHidden = "isToolbarHidden"
        static let lastRemoteURL = "lastRemoteURL"
        static let lastThemeWasDark = "lastThemeWasDark"
    }

    private let defaults: UserDefaults

    @Published var biometricLockEnabled: Bool {
        didSet { defaults.set(biometricLockEnabled, forKey: Keys.biometricLockEnabled) }
    }

    @Published var keepScreenOn: Bool {
        didSet {
            defaults.set(keepScreenOn, forKey: Keys.keepScreenOn)
            UIApplication.shared.isIdleTimerDisabled = keepScreenOn
        }
    }

    /// 全屏模式：隐藏原生工具栏，只留一个淡色的悬浮按钮，把屏幕尽量让给工作区。
    @Published var isToolbarHidden: Bool {
        didSet { defaults.set(isToolbarHidden, forKey: Keys.isToolbarHidden) }
    }

    /// 上次打开的远控页面（设备链接或设备列表页）；OAuth 回调这类一次性地址不会被记进来。
    var lastRemoteURL: URL? {
        get { defaults.string(forKey: Keys.lastRemoteURL).flatMap { URL(string: $0) } }
        set {
            if let newValue {
                defaults.set(newValue.absoluteString, forKey: Keys.lastRemoteURL)
            } else {
                defaults.removeObject(forKey: Keys.lastRemoteURL)
            }
        }
    }

    /// 页面上次用的主题，决定冷启动首帧的底色，避免深色用户看到白屏闪烁。
    var lastThemeWasDark: Bool {
        get { defaults.object(forKey: Keys.lastThemeWasDark) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.lastThemeWasDark) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        biometricLockEnabled = defaults.bool(forKey: Keys.biometricLockEnabled)
        keepScreenOn = defaults.bool(forKey: Keys.keepScreenOn)
        isToolbarHidden = defaults.bool(forKey: Keys.isToolbarHidden)
        UIApplication.shared.isIdleTimerDisabled = keepScreenOn
    }
}
