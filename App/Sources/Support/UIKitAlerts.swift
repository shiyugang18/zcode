import UIKit

struct WebAlertAction {
    enum Style {
        case normal
        case cancel
        case destructive

        var uiKitStyle: UIAlertAction.Style {
            switch self {
            case .normal: return .default
            case .cancel: return .cancel
            case .destructive: return .destructive
            }
        }
    }

    let title: String
    let style: Style
    let handler: (UIAlertController) -> Void

    static func normal(_ title: String, handler: @escaping (UIAlertController) -> Void = { _ in }) -> WebAlertAction {
        WebAlertAction(title: title, style: .normal, handler: handler)
    }

    static func cancel(_ title: String, handler: @escaping (UIAlertController) -> Void = { _ in }) -> WebAlertAction {
        WebAlertAction(title: title, style: .cancel, handler: handler)
    }

    static func destructive(_ title: String, handler: @escaping (UIAlertController) -> Void = { _ in }) -> WebAlertAction {
        WebAlertAction(title: title, style: .destructive, handler: handler)
    }
}

extension UIAlertController {
    /// 在最顶层的控制器上弹出一个 UIAlertController。
    ///
    /// 页面的 alert / confirm / prompt 必须回调 completionHandler 才会继续执行；
    /// 此刻若有别的弹窗或转场，稍后重试，多次失败后走“取消”分支，保证一定会回调。
    static func present(title: String?,
                        message: String?,
                        actions: [WebAlertAction],
                        initialText: String? = nil,
                        attempt: Int = 0) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        if let initialText {
            alert.addTextField { $0.text = initialText }
        }
        for action in actions {
            alert.addAction(UIAlertAction(title: action.title, style: action.style.uiKitStyle) { _ in
                action.handler(alert)
            })
        }

        guard var presenter = UIViewController.topMost(),
              !(presenter is UIAlertController),
              !presenter.isBeingPresented,
              !presenter.isBeingDismissed
        else {
            guard attempt < 8 else {
                let fallback = actions.first(where: { $0.style == .cancel }) ?? actions.first
                fallback?.handler(alert)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                present(title: title,
                        message: message,
                        actions: actions,
                        initialText: initialText,
                        attempt: attempt + 1)
            }
            return
        }

        while let presented = presenter.presentedViewController {
            presenter = presented
        }
        presenter.present(alert, animated: true)
    }
}

extension UIViewController {
    /// 当前前台 scene 里最顶层的控制器（穿过所有已 present 的 sheet / 全屏页）。
    static func topMost() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        guard let root = scene?.windows.first(where: \.isKeyWindow)?.rootViewController else {
            return nil
        }
        var current = root
        while let presented = current.presentedViewController {
            current = presented
        }
        return current
    }
}
