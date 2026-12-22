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
                } header: {
                    Text(tr("显示", "Display"))
                } footer: {
                    Text(tr("盯着任务输出的时候不会被自动锁屏打断。",
                            "Prevents auto-lock while you watch task output."))
                }

                Section {
                    Button {
                        dismiss()
                        web.openDeviceList()
                    } label: {
                        Label(tr("设备列表", "Device List"), systemImage: "desktopcomputer")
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
                    LabeledContent(tr("版本", "Version"), value: AppVersion.display)
                } header: {
                    Text(tr("关于", "About"))
                } footer: {
                    Text(tr("ZCode Remote 是官方 Web 远程控制页面的原生外壳，"
                            + "登录、配对与消息收发均在页面内完成。",
                            "ZCode Remote is a native shell around the official web remote control page. "
                            + "Sign-in, pairing and messaging all happen inside the page.")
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
