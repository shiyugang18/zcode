import Foundation
import UIKit

/// 已扫码或手动保存过的远控连接，用于首页「快捷进入」与刷新时恢复参数。
struct SavedConnection: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var urlString: String
    var deviceName: String?
    var lastUsedAt: Date

    var url: URL? { URL(string: urlString) }

    var displayTitle: String {
        if let deviceName, !deviceName.isEmpty {
            return deviceName
        }
        return name
    }
}

/// 用户偏好与连接配置，全部落在 UserDefaults。
final class AppSettings: ObservableObject {
    private enum Keys {
        static let biometricLockEnabled = "biometricLockEnabled"
        static let keepScreenOn = "keepScreenOn"
        static let showTopToolbar = "showTopToolbar"
        static let autoConnectOnLaunch = "autoConnectOnLaunch"
        static let lastRemoteURL = "lastRemoteURL"
        static let recentConnections = "recentConnections"
        static let lastThemeWasDark = "lastThemeWasDark"
        static let language = "appLanguage"
        static let connectionName = "connectionName"
        static let connectionUsername = "connectionUsername"
        static let connectionPassword = "connectionPassword"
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

    /// 是否显示顶部固定工具栏；默认 false（全屏工作区 + 右侧边缘悬浮「+」菜单，对齐 Zcode Mobile）。
    @Published var showTopToolbar: Bool {
        didSet { defaults.set(showTopToolbar, forKey: Keys.showTopToolbar) }
    }

    /// 下次冷启动时是否自动进入上次已连接的工作区（主动点「断开连接」后置为 false，但仍保留快捷入口）。
    @Published var autoConnectOnLaunch: Bool {
        didSet { defaults.set(autoConnectOnLaunch, forKey: Keys.autoConnectOnLaunch) }
    }

    /// 历史已扫码 / 保存的连接列表（按最近使用倒序，供首页一键快捷进入）。
    @Published var recentConnections: [SavedConnection] {
        didSet { persistRecentConnections() }
    }

    /// 界面语言设置（改动后通过 @Published 立即驱动整棵 SwiftUI 视图树刷新文案）。
    @Published var language: AppLanguage {
        didSet { L10n.setOverride(language) }
    }

    /// 连接设置里的自定义工作区名称（默认「我的 ZCode」）。
    @Published var connectionName: String {
        didSet { defaults.set(connectionName, forKey: Keys.connectionName) }
    }

    /// 可选连接凭据（与 Zcode Mobile 连接设置表单保持一致，官方远控通常留空）。
    @Published var connectionUsername: String {
        didSet { defaults.set(connectionUsername, forKey: Keys.connectionUsername) }
    }

    @Published var connectionPassword: String {
        didSet { defaults.set(connectionPassword, forKey: Keys.connectionPassword) }
    }

    /// 上次打开的完整远控链接（优先保留带 sid/mid 的设备链接，不会被页面 replaceState 覆盖）。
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
        let savedLanguage = defaults.string(forKey: Keys.language).flatMap(AppLanguage.init(rawValue:)) ?? .auto
        L10n.override = savedLanguage
        language = savedLanguage
        biometricLockEnabled = defaults.bool(forKey: Keys.biometricLockEnabled)
        keepScreenOn = defaults.bool(forKey: Keys.keepScreenOn)
        showTopToolbar = defaults.bool(forKey: Keys.showTopToolbar)
        autoConnectOnLaunch = defaults.object(forKey: Keys.autoConnectOnLaunch) as? Bool ?? true
        let storedName = defaults.string(forKey: Keys.connectionName)?.trimmingCharacters(in: .whitespacesAndNewlines)
        connectionName = (storedName?.isEmpty == false) ? storedName! : "我的 ZCode"
        connectionUsername = defaults.string(forKey: Keys.connectionUsername) ?? ""
        connectionPassword = defaults.string(forKey: Keys.connectionPassword) ?? ""

        if let data = defaults.data(forKey: Keys.recentConnections),
           let decoded = try? JSONDecoder().decode([SavedConnection].self, from: data) {
            recentConnections = decoded
        } else {
            recentConnections = []
        }

        UIApplication.shared.isIdleTimerDisabled = keepScreenOn
    }

    /// 记录一次成功扫码/打开的设备连接，同设备自动更新为最新二维码链接并置顶。
    func saveRecentConnection(url: URL, deviceName: String?, preferredName: String? = nil) {
        let normalizedDevice = deviceName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let label: String
        if let preferredName, !preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            label = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let normalizedDevice, !normalizedDevice.isEmpty {
            label = normalizedDevice
        } else {
            label = connectionName
        }

        // 以设备名（若存在）或完整 URL 去重：电脑重新生成二维码后，同一台电脑只保留最新链接
        let key: String
        if let normalizedDevice, !normalizedDevice.isEmpty {
            key = "device:" + normalizedDevice.lowercased()
        } else {
            key = "url:" + url.absoluteString
        }

        var list = recentConnections.filter { $0.id != key && $0.urlString != url.absoluteString }
        let entry = SavedConnection(
            id: key,
            name: label,
            urlString: url.absoluteString,
            deviceName: normalizedDevice,
            lastUsedAt: Date()
        )
        list.insert(entry, at: 0)
        if list.count > 5 {
            list = Array(list.prefix(5))
        }
        recentConnections = list
    }

    func removeRecentConnection(_ item: SavedConnection) {
        recentConnections.removeAll { $0.id == item.id }
        if lastRemoteURL?.absoluteString == item.urlString {
            lastRemoteURL = recentConnections.first?.url
        }
    }

    func clearRecentConnections() {
        recentConnections = []
        lastRemoteURL = nil
    }

    private func persistRecentConnections() {
        if let data = try? JSONEncoder().encode(recentConnections) {
            defaults.set(data, forKey: Keys.recentConnections)
        }
    }
}
