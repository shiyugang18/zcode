import SwiftUI

struct RootView: View {
    // 依赖显式传入而不是走 environmentObject：
    // 带 private 无默认值属性的结构体，合成出的初始化器会变成 private，跨文件构造会编译失败。
    @ObservedObject var settings: AppSettings
    @ObservedObject var web: RemoteWebModel
    @ObservedObject var lock: AppLockController
    @ObservedObject var network: NetworkMonitor

    @State private var isScannerPresented = false
    @State private var isConnectionSettingsPresented = false

    private var isShowingFailure: Bool {
        if case .failed = web.phase {
            return true
        }
        return false
    }

    var body: some View {
        ZStack {
            if web.isConnected {
                connectedWorkspace
            } else {
                WorkspaceConnectView(
                    settings: settings,
                    onScan: { isScannerPresented = true },
                    onOpenConnectionSettings: presentConnectionSettings,
                    onConnect: { web.open($0) },
                    onStatusMessage: { web.showToast($0) }
                )
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !network.isOnline {
                OfflineBanner()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: web.toast)
        .animation(.easeInOut(duration: 0.22), value: web.isConnected)
        .overlay(alignment: .bottom) {
            if let toast = web.toast {
                ToastView(text: toast)
                    .padding(.bottom, web.isConnected ? 20 : 152)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // 全屏悬浮模式（默认开启，对齐 Zcode Mobile）：无顶栏，右侧边缘悬浮「+」可展开菜单
        .overlay {
            if web.isConnected, !settings.showTopToolbar, !isShowingFailure {
                FloatingControls(
                    web: web,
                    settings: settings,
                    onScan: { isScannerPresented = true },
                    onConnectionSettings: presentConnectionSettings
                )
            }
        }
        // 居中磨砂「连接设置」浮层卡片（1:1 还原 Zcode Mobile）
        .overlay {
            if isConnectionSettingsPresented {
                ConnectionSettingsModal(
                    settings: settings,
                    initialURLString: web.editableURLString,
                    isConnected: web.isConnected,
                    onScan: { isScannerPresented = true },
                    onConnect: { web.open($0) },
                    onDisconnect: { web.disconnect() },
                    onOpenAppSettings: { web.sheet = .settings },
                    onDismiss: dismissConnectionSettings
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(10)
            }
        }
        // 应用锁盖在最上层；上锁时顺手收起已弹出的 sheet / 扫码页 / 浮层
        .overlay {
            if lock.isLocked {
                LockScreenView(lock: lock)
                    .zIndex(20)
            }
        }
        .onChange(of: lock.isLocked) { locked in
            guard locked else { return }
            isScannerPresented = false
            isConnectionSettingsPresented = false
            web.sheet = nil
        }
        .preferredColorScheme(web.isConnected ? (web.isDarkTheme ? .dark : .light) : .dark)
        .sheet(item: $web.sheet) { sheet in
            switch sheet {
            case .settings:
                SettingsSheet(settings: settings, web: web, lock: lock)
            case .share(let items):
                ShareSheet(items: items)
            case .safari(let url):
                SafariView(url: url) { web.sheet = nil }
            }
        }
        .fullScreenCover(isPresented: $isScannerPresented) {
            QRScannerScreen { url in
                web.open(url)
            }
        }
    }

    private var connectedWorkspace: some View {
        ZStack(alignment: .top) {
            Color(uiColor: web.isDarkTheme ? .remoteDarkBackground : .remoteLightBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                if settings.showTopToolbar {
                    MainToolbar(
                        web: web,
                        settings: settings,
                        onScan: { isScannerPresented = true },
                        onConnectionSettings: presentConnectionSettings,
                        onSettings: { web.sheet = .settings }
                    )
                }
                if case .failed(let message) = web.phase {
                    FailureView(
                        message: message,
                        onRetry: { web.reload() },
                        onScan: { isScannerPresented = true },
                        onDisconnect: { web.disconnect() },
                        onOpenInSafari: { web.openInSafari() }
                    )
                } else {
                    RemoteWebView(model: web)
                }
            }
            // 键盘交给 WKWebView 自己处理（和 Safari 一致：布局视口不变，把聚焦的输入框滚到键盘上方）。
            .ignoresSafeArea(.keyboard, edges: .bottom)

            // 悬浮无顶栏模式下，顶部安全区边缘保留一条极细的 2pt 加载进度条
            if !settings.showTopToolbar, web.phase == .loading {
                GeometryReader { proxy in
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: max(proxy.size.width * web.progress, 12), height: 2)
                }
                .frame(height: 2)
                .allowsHitTesting(false)
            }
        }
    }

    private func presentConnectionSettings() {
        withAnimation(.easeOut(duration: 0.2)) {
            isConnectionSettingsPresented = true
        }
    }

    private func dismissConnectionSettings() {
        withAnimation(.easeOut(duration: 0.18)) {
            isConnectionSettingsPresented = false
        }
    }
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.white)
            .lineLimit(2)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
    }
}

struct OfflineBanner: View {
    var body: some View {
        Label(tr("网络已断开", "Offline"), systemImage: "wifi.slash")
            .font(.footnote.weight(.medium))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color.orange)
            .foregroundStyle(.white)
    }
}
