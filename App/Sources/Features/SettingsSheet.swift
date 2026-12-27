import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var web: RemoteWebModel
    @ObservedObject var lock: AppLockController
    @Environment(\.dismiss) private var dismiss

    @State private var isConfirmingClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 10) {
                        BrandTile(size: 64)
                        Text(AppIdentity.name)
                            .font(.title3.weight(.bold))
                        Text(AppVersion.display)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                Section {
                    Picker(selection: $settings.language) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    } label: {
                        Label("Language / 语言", systemImage: "globe")
                    }
                } header: {
                    Text(tr("语言", "Language"))
                }

                Section {
                    Toggle(isOn: $settings.biometricLockEnabled) {
                        Label(tr("应用锁", "App Lock"), systemImage: "lock.shield")
                    }
                    .disabled(!lock.isProtectionAvailable)
                    Text(lockFootnote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text(tr("安全", "Security"))
                }

                Section {
                    Toggle(isOn: $settings.keepScreenOn) {
                        Label(tr("屏幕常亮", "Keep Screen On"), systemImage: "sun.max")
                    }
                    Toggle(isOn: $settings.showTopToolbar) {
                        Label(tr("显示顶部固定工具栏", "Show Fixed Top Toolbar"), systemImage: "rectangle.topthird.inset.filled")
                    }
                } header: {
                    Text(tr("显示", "Display"))
                } footer: {
                    Text(tr("关闭顶部工具栏时采用全屏工作区与右侧悬浮「+」菜单；开启屏幕常亮可防止查看任务输出时自动息屏。",
                            "When the fixed top toolbar is off, a full-screen workspace with a right-edge floating menu is used."))
                }

                Section {
                    if web.isConnected {
                        Button {
                            dismiss()
                            web.disconnect()
                        } label: {
                            Label(tr("断开当前连接", "Disconnect Workspace"), systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                    Button(role: .destructive) {
                        isConfirmingClear = true
                    } label: {
                        Label(tr("退出登录并清除网站数据", "Sign Out & Clear Website Data"), systemImage: "trash")
                    }
                } header: {
                    Text(tr("数据", "Data"))
                } footer: {
                    Text(tr("清除后需要重新登录 Z.ai 账号；已打开的电脑需重新扫码。",
                            "You'll need to sign in to Z.ai again and rescan your desktop's QR code."))
                }

                Section {
                    NavigationLink {
                        DiagnosticsView(web: web)
                    } label: {
                        Label(tr("诊断信息", "Diagnostics"), systemImage: "stethoscope")
                    }
                    Link(destination: URL(string: "https://zcode.z.ai/docs")!) {
                        Label(tr("ZCode 文档", "ZCode Docs"), systemImage: "book")
                    }
                } header: {
                    Text(tr("关于", "About"))
                } footer: {
                    Text(tr("\(AppIdentity.name) 是面向桌面端 ZCode 工作区的第三方移动端客户端，"
                            + "登录、配对与消息收发均在官方页面内完成。",
                            "\(AppIdentity.name) is an independent third-party mobile client for the ZCode desktop workspace. "
                            + "Sign-in, pairing and messaging all happen inside the official page.")
                         + tr("\n诊断信息只记录原生壳这边的导航和加载事件，不含参数值和登录内容。",
                              "\nDiagnostics only record navigation and loading events on the native side — "
                              + "no parameter values, no sign-in content."))
                }
            }
            .navigationTitle(tr("设置", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("完成", "Done")) { dismiss() }
                }
            }
            .confirmationDialog(
                tr("退出登录并清除网站数据？", "Sign out and clear website data?"),
                isPresented: $isConfirmingClear,
                titleVisibility: .visible
            ) {
                Button(tr("清除", "Clear"), role: .destructive) {
                    dismiss()
                    web.clearWebsiteData()
                }
                Button(tr("取消", "Cancel"), role: .cancel) {}
            } message: {
                Text(tr("清除后需要重新登录 Z.ai 账号。", "You'll need to sign in to Z.ai again."))
            }
        }
    }

    private var lockFootnote: String {
        if lock.isProtectionAvailable {
            return tr("回到前台时需要 \(lock.biometryDescription) 或密码才能继续。",
                      "Requires \(lock.biometryDescription) or your passcode when you return.")
        }
        return tr("此设备未设置密码，无法启用应用锁。",
                  "This device has no passcode, so App Lock can't be used.")
    }
}
