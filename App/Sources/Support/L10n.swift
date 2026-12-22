import Foundation

/// 轻量双语：按系统首选语言在中文 / 英文间切换。
/// 文案量很小，直接写在调用处比引入 .lproj 变体组更好维护。
func tr(_ zh: String, _ en: String) -> String {
    let preferred = Locale.preferredLanguages.first ?? ""
    return preferred.hasPrefix("zh") ? zh : en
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
