import SwiftUI

/// 1:1 复刻 Zcode Mobile 的可拖动边缘悬浮控制按钮：
/// - 收起态：半透明磨砂「+」悬浮按钮，支持全屏自由拖动，松手后弹性吸附到最近的左/右屏幕边缘并记忆位置；
/// - 展开态：根据当前停靠在左/右边缘自动朝屏幕内侧展开深色磨砂悬浮菜单，点击菜单外自动收起。
struct FloatingControls: View {
    @ObservedObject var web: RemoteWebModel
    @ObservedObject var settings: AppSettings
    let onScan: () -> Void
    let onConnectionSettings: () -> Void

    @AppStorage("floatingButtonDockedLeft") private var isDockedLeft = false
    @AppStorage("floatingButtonYRatio") private var savedYRatio = 0.38

    @State private var isExpanded = false
    @State private var isDragging = false
    @State private var hasStartedDrag = false
    @State private var position: CGPoint?
    @State private var dragStartPosition: CGPoint = .zero

    private let handleWidth: CGFloat = 40
    private let handleHeight: CGFloat = 42
    private let edgeInset: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let minX = edgeInset + handleWidth / 2
            let maxX = max(minX, size.width - edgeInset - handleWidth / 2)
            let minY: CGFloat = 70
            let maxY = max(minY + 40, size.height - 96)

            let restingPos = CGPoint(
                x: isDockedLeft ? minX : maxX,
                y: min(max(size.height * CGFloat(savedYRatio), minY), maxY)
            )
            let currentPos = position ?? restingPos

            ZStack(alignment: .topLeading) {
                if isExpanded {
                    Color.black.opacity(0.001)
                        .ignoresSafeArea()
                        .onTapGesture {
                            collapse()
                        }

                    let menuHeightEstimate: CGFloat = web.shouldShowBackButton ? 336 : 296
                    let menuTop = min(
                        max(currentPos.y - handleHeight / 2, 64),
                        max(64, size.height - menuHeightEstimate - 24)
                    )

                    HStack(spacing: 0) {
                        if !isDockedLeft { Spacer(minLength: 0) }
                        expandedMenu
                            .padding(.horizontal, 10)
                            .transition(
                                .scale(scale: 0.88, anchor: isDockedLeft ? .leading : .trailing)
                                .combined(with: .opacity)
                            )
                        if isDockedLeft { Spacer(minLength: 0) }
                    }
                    .padding(.top, menuTop)
                } else {
                    collapsedHandle
                        .scaleEffect(isDragging ? 1.08 : 1.0)
                        .position(currentPos)
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("floatingCanvas"))
                                .onChanged { value in
                                    if !hasStartedDrag {
                                        hasStartedDrag = true
                                        dragStartPosition = currentPos
                                    }
                                    let dist = hypot(value.translation.width, value.translation.height)
                                    if !isDragging && dist >= 8 {
                                        isDragging = true
                                        Haptics.tap()
                                    }
                                    if isDragging {
                                        let nextX = min(max(dragStartPosition.x + value.translation.width, minX), maxX)
                                        let nextY = min(max(dragStartPosition.y + value.translation.height, minY), maxY)
                                        position = CGPoint(x: nextX, y: nextY)
                                    }
                                }
                                .onEnded { value in
                                    let wasDragging = isDragging
                                    hasStartedDrag = false
                                    isDragging = false

                                    if !wasDragging {
                                        Haptics.tap()
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                            isExpanded = true
                                        }
                                    } else {
                                        let predictedX = dragStartPosition.x + value.predictedEndTranslation.width
                                        let snapLeft = predictedX < size.width / 2
                                        let finalX = snapLeft ? minX : maxX
                                        let finalY = min(max((position ?? currentPos).y, minY), maxY)
                                        isDockedLeft = snapLeft
                                        savedYRatio = Double(finalY / max(size.height, 1))
                                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                            position = CGPoint(x: finalX, y: finalY)
                                        }
                                    }
                                }
                        )
                        .accessibilityLabel(tr("悬浮菜单（可拖动位置）", "Floating menu (draggable)"))
                }
            }
            .coordinateSpace(name: "floatingCanvas")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                position = restingPos
            }
            .onChange(of: size) { newSize in
                let newMinX = edgeInset + handleWidth / 2
                let newMaxX = max(newMinX, newSize.width - edgeInset - handleWidth / 2)
                let newMaxY = max(minY + 40, newSize.height - 96)
                position = CGPoint(
                    x: isDockedLeft ? newMinX : newMaxX,
                    y: min(max(newSize.height * CGFloat(savedYRatio), minY), newMaxY)
                )
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.85), value: isDragging)
    }

    private var collapsedHandle: some View {
        Image(systemName: "plus")
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.white.opacity(isDragging ? 0.95 : 0.78))
            .frame(width: handleWidth, height: handleHeight)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .background(
                Color(red: 0.14, green: 0.15, blue: 0.17).opacity(isDragging ? 0.75 : 0.56),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(isDragging ? 0.28 : 0.15), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.34), radius: isDragging ? 14 : 10, y: 4)
            .contentShape(Rectangle())
    }

    private var expandedMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            if web.shouldShowBackButton {
                menuRow(icon: "chevron.left", title: tr("返回", "Back")) {
                    web.goBack()
                }
            }

            menuRow(icon: "sidebar.left", title: tr("会话列表", "Conversations")) {
                web.toggleSidebar()
            }

            menuRow(icon: "qrcode.viewfinder", title: tr("扫码连接", "Scan QR")) {
                onScan()
            }

            menuRow(icon: "arrow.clockwise", title: tr("刷新", "Refresh")) {
                web.reload()
            }

            menuRow(icon: "slider.horizontal.3", title: tr("连接设置", "Settings")) {
                onConnectionSettings()
            }

            menuRow(icon: "wifi.slash", title: tr("断开连接", "Disconnect")) {
                web.disconnect()
            }

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 0.5)
                .padding(.vertical, 3)
                .padding(.horizontal, 6)

            menuRow(icon: "xmark", title: tr("收起", "Collapse"), muted: true) {}
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(minWidth: 142)
        .fixedSize(horizontal: true, vertical: true)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(
            Color(red: 0.13, green: 0.14, blue: 0.16).opacity(0.80),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
    }

    private func menuRow(
        icon: String,
        title: String,
        muted: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.tap()
            collapse()
            action()
        } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(muted ? Color.white.opacity(0.70) : .white)
                    .frame(width: 20, alignment: .center)
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(muted ? Color.white.opacity(0.75) : .white)
                    .lineLimit(1)
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func collapse() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            isExpanded = false
        }
    }
}
