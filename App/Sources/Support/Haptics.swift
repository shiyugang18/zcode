import UIKit

enum Haptics {
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

extension UIColor {
    /// 与远控页面的 <meta name="theme-color"> 保持一致，避免原生 / 网页交界处闪色。
    static let remoteDarkBackground = UIColor(red: 22 / 255, green: 22 / 255, blue: 22 / 255, alpha: 1)
    static let remoteLightBackground = UIColor(red: 248 / 255, green: 248 / 255, blue: 248 / 255, alpha: 1)
}
