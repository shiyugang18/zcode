import Foundation

enum AppIdentity {
    static let name = "Zcode Mobile"
}

/// 界面语言模式：自动跟随系统，或手动锁定简体中文 / English（与 Zcode Mobile 的 Language / 语言 切换一致）。
enum AppLanguage: String, CaseIterable, Identifiable {
    case auto
    case zhHans = "zh-Hans"
    case en

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return tr("跟随系统", "Automatic")
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

enum L10n {
    private static let storageKey = "appLanguage"

    static var override: AppLanguage = {
        let raw = UserDefaults.standard.string(forKey: storageKey)
        return raw.flatMap(AppLanguage.init(rawValue:)) ?? .auto
    }()

    static var isChinese: Bool {
        switch override {
        case .zhHans:
            return true
        case .en:
            return false
        case .auto:
            let preferred = Locale.preferredLanguages.first ?? ""
            return preferred.hasPrefix("zh")
        }
    }

    static func setOverride(_ language: AppLanguage) {
        override = language
        UserDefaults.standard.set(language.rawValue, forKey: storageKey)
    }
}

/// 轻量双语：支持自动跟随系统，也支持在连接页通过「Language / 语言」实时切换。
func tr(_ zh: String, _ en: String) -> String {
    L10n.isChinese ? zh : en
}

enum AppVersion {
    static var marketing: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    static var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    static var display: String { "\(marketing) (\(build))" }
}
