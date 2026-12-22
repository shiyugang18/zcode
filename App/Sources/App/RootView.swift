import SwiftUI

struct RootView: View {
    // 依赖显式传入而不是走 environmentObject：
    // 带 private 无默认值属性的结构体，合成出的初始化器会变成 private，跨文件构造会编译失败。
    @ObservedObject var settings: AppSettings
    @ObservedObject var web: RemoteWebModel
    @ObservedObject var lock: AppLockController
    @ObservedObject var network: NetworkMonitor

    @State private var isScannerPresented = false

    private var isShowingFailure: Bool {
        if case .failed = web.phase {
            return true
        }
        return false
    }

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                if !settings.isToolbarHidden {
                    MainToolbar(
                        web: web,
                        settings: settings,
                        onScan: { isScannerPresented = true },
                        onSettings: { web.sheet = .settings }
                    )
                }
                if case .failed(let message) = web.phase {
                    FailureView(
                        message: message,
                        onRetry: { web.reload() },
                        onOpenInSafari: { web.openInSafari() }
                    )
                } else {
                    RemoteWebView(model: web)
                }
            }
            // 键盘交给 WKWebView 自己处理（和 Safari 一致：布局视口不变，把聚焦的输入框滚到键盘上方）。
            // 页面是按手机 Safari 的行为开发的；如果让 SwiftUI 收缩安全区，网页重排的同时 WKWebView
            // 也会按键盘高度滚一次，两边各让一步，内容反而被顶过头。
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .safeAreaInset(edge: .top, spacing: 0) {
                if !network.isOnline {
                    OfflineBanner()
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: web.toast)
        .overlay(alignment: .bottom) {
            if let toast = web.toast {
                ToastView(text: toast)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // 全屏模式：工具栏隐藏后，右侧边缘留一个淡色悬浮按钮
        .overlay(alignment: .trailing) {
            if settings.isToolbarHidden, !isShowingFailure {
                VStack(spacing: 0) {
                    // 固定高度的间隔：用弹性 Spacer 的话两个 Spacer 会平分空间，按钮就跑到正中去了
                    Spacer().frame(height: 140)
                    FloatingControls(web: web, settings: settings, onScan: { isScannerPresented = true })
                    Spacer(minLength: 0)
                }
                .padding(.trailing, 2)
            }
        }
        // 应用锁盖在最上层；上锁时顺手收起已弹出的 sheet / 扫码页
        .overlay {
            if lock.isLocked {
                LockScreenView(lock: lock)
            }
        }
        .onChange(of: lock.isLocked) { locked in
            guard locked else { return }
            isScannerPresented = false
            web.sheet = nil
        }
        .preferredColorScheme(web.isDarkTheme ? .dark : .light)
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
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .lineLimit(2)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 6, y: 2)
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
