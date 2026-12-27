import SwiftUI

/// Zcode Mobile 原生界面的视觉规范：1:1 还原深色工作区美学。
///
/// 深曜石蓝黑底 + 左上青光/右下靛蓝环境光 + 青蓝渐变强调色 + 细描边半透明控件。
enum Theme {
    // 核心青蓝渐变色（对齐 App Store 截图实测色值）
    static let cyan = Color(red: 0.36, green: 0.84, blue: 0.98)          // #5CD6FA
    static let blue = Color(red: 0.28, green: 0.49, blue: 0.96)          // #477DF5
    static let skyLink = Color(red: 0.24, green: 0.65, blue: 0.90)       // #3CA5E5
    static let fieldIconCyan = Color(red: 0.35, green: 0.81, blue: 0.96) // #59CFF5

    /// 水平青蓝渐变：用于底部主按钮「扫描二维码连接」
    static let accent = LinearGradient(
        colors: [cyan, blue],
        startPoint: .leading,
        endPoint: .trailing
    )

    /// 对角线青蓝渐变：用于左上角 Z 徽章与居中二维码主视觉方块
    static let tileAccent = LinearGradient(
        colors: [cyan, blue],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// 弹窗主按钮渐变（对齐「连接设置」里的「保存并打开」柔和青靛渐变）
    static let modalButtonAccent = LinearGradient(
        colors: [
            Color(red: 0.33, green: 0.67, blue: 0.77),
            Color(red: 0.26, green: 0.42, blue: 0.79),
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    /// 单色图标强调色
    static let accentTint = skyLink

    // 深色工作区层级底色
    static let canvasDark = Color(red: 0.025, green: 0.039, blue: 0.063)    // #060A10
    static let railDark = Color(red: 0.032, green: 0.047, blue: 0.072)      // #080C12
    static let dockDark = Color(red: 0.075, green: 0.088, blue: 0.110)      // #13161C
    static let inputDark = Color(red: 0.105, green: 0.120, blue: 0.145)     // #1B1F25
    static let secondaryFillDark = Color(red: 0.125, green: 0.142, blue: 0.172) // #20242C
    static let hairline = Color.white.opacity(0.08)
    static let controlBorder = Color.white.opacity(0.11)

    // 居中「连接设置」浮层卡片配色（对齐截图 #24272B / #1E2023）
    static let modalSurface = Color(red: 0.145, green: 0.153, blue: 0.169)  // #25272B
    static let modalFieldFill = Color(red: 0.114, green: 0.122, blue: 0.133) // #1D1F22
    static let modalFieldBorder = Color.white.opacity(0.09)
    static let modalBorder = Color.white.opacity(0.14)

    // 文字层级
    static let textSecondary = Color(red: 0.56, green: 0.60, blue: 0.65)    // #8F98A6
    static let textTertiary = Color(red: 0.42, green: 0.46, blue: 0.52)     // #6B7585

    static let cornerRadius: CGFloat = 14
    static let buttonHeight: CGFloat = 48
}

/// 工作区深色环境底：深蓝黑画布 + 左上青光晕 + 右下靛蓝光晕（1:1 对齐 Zcode Mobile）
struct AmbientBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        return ZStack {
            (dark ? Theme.canvasDark : Color(red: 0.96, green: 0.97, blue: 0.99))
            RadialGradient(
                colors: [
                    Color(red: 0.18, green: 0.60, blue: 0.78).opacity(dark ? 0.22 : 0.16),
                    .clear,
                ],
                center: UnitPoint(x: 0.08, y: 0.06),
                startRadius: 10,
                endRadius: 340
            )
            RadialGradient(
                colors: [
                    Color(red: 0.22, green: 0.36, blue: 0.85).opacity(dark ? 0.18 : 0.12),
                    .clear,
                ],
                center: UnitPoint(x: 0.92, y: 0.94),
                startRadius: 10,
                endRadius: 380
            )
        }
        .ignoresSafeArea()
    }
}

/// ZCode 几何标志（上横杠、主斜杠、下横杠三笔），可用于关于页等大尺寸展示。
struct ZCodeMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 134.4, y: 0.13))
        path.addLine(to: CGPoint(x: 116.48, y: 25.60))
        path.addCurve(to: CGPoint(x: 104.06, y: 32.00),
                      control1: CGPoint(x: 113.665, y: 29.57),
                      control2: CGPoint(x: 109.05, y: 32.00))
        path.addLine(to: CGPoint(x: 6.4, y: 32.00))
        path.addLine(to: CGPoint(x: 6.4, y: 0))
        path.closeSubpath()

        path.move(to: CGPoint(x: 256, y: 0.13))
        path.addLine(to: CGPoint(x: 102.40, y: 217.73))
        path.addLine(to: CGPoint(x: 0, y: 217.73))
        path.addLine(to: CGPoint(x: 153.60, y: 0.13))
        path.closeSubpath()

        path.move(to: CGPoint(x: 121.60, y: 217.73))
        path.addLine(to: CGPoint(x: 139.65, y: 192.13))
        path.addCurve(to: CGPoint(x: 152.07, y: 185.73),
                      control1: CGPoint(x: 142.465, y: 188.166),
                      control2: CGPoint(x: 147.076, y: 185.734))
        path.addLine(to: CGPoint(x: 249.60, y: 185.73))
        path.addLine(to: CGPoint(x: 249.60, y: 217.73))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 256, y: rect.height / 218))
    }
}

/// 左上角蓝色渐变圆角块里的白色 Z 徽章（对齐 Zcode Mobile 左侧边栏顶部图标）
struct BrandTile: View {
    var size: CGFloat = 36

    var body: some View {
        Text("Z")
            .font(.system(size: size * 0.54, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Theme.tileAccent, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .shadow(color: Theme.cyan.opacity(0.28), radius: size * 0.28, y: 2)
    }
}

/// 页面居中的青蓝渐变主视觉图标方块（64×64pt，白图标 + 柔光阴影）
struct HeroTile: View {
    let systemImage: String
    var size: CGFloat = 64

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.44, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Theme.tileAccent, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .shadow(color: Theme.blue.opacity(0.35), radius: 18, y: 6)
    }
}

/// 按钮里的图标 + 文字。`iconTint` 为 nil 时跟随按钮文字颜色
struct ActionLabel: View {
    let title: String
    let systemImage: String
    var iconTint: Color?

    var body: some View {
        HStack(spacing: 8) {
            if let iconTint {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(iconTint)
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
            }
            Text(title)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
    }
}

/// 主按钮：水平青蓝渐变、白字（对齐底部「扫描二维码连接」）
struct PrimaryActionButtonStyle: ButtonStyle {
    var expands = true
    var height = Theme.buttonHeight
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(maxWidth: expands ? .infinity : nil, minHeight: height)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .shadow(color: Theme.blue.opacity(0.25), radius: 10, y: 4)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 弹窗主按钮：柔和青靛渐变（对齐「连接设置」里的「保存并打开」）
struct ModalPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white.opacity(0.95))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Theme.modalButtonAccent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 次级按钮：深灰半透明底 + 细描边（对齐底部「相册导入」和「手动输入」）
struct SecondaryActionButtonStyle: ButtonStyle {
    var expands = true
    var foreground: Color = Theme.skyLink
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let dark = colorScheme == .dark
        let fill = dark ? Theme.secondaryFillDark : Color.black.opacity(0.05)
        let border = dark ? Theme.controlBorder : Color.black.opacity(0.08)
        return configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 14)
            .frame(maxWidth: expands ? .infinity : nil, minHeight: Theme.buttonHeight)
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(border, lineWidth: 1)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 底部固定操作区：深灰抬升面板 + 顶部 1px 分隔线，延伸至底部安全区之外
struct ActionDock<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        return VStack(spacing: 12) {
            content()
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .background(dark ? Theme.dockDark : Color(red: 0.93, green: 0.94, blue: 0.96),
                    ignoresSafeAreaEdges: .bottom)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(dark ? Theme.hairline : Color.black.opacity(0.08))
                .frame(height: 1)
        }
    }
}

/// 操作区最下面的一行说明
struct DockFootnote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.textTertiary)
            .multilineTextAlignment(.center)
            .padding(.top, 2)
    }
}
