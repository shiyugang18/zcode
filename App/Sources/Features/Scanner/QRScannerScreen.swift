import SwiftUI
import UIKit
import ZCodeRemoteCore

/// 让 SwiftUI 侧能命令正在展示的扫描控制器（目前只有“继续扫”）。
final class ScannerControl {
    fileprivate weak var controller: QRScannerController?

    func resume() {
        controller?.resumeScanning()
    }
}

struct QRScannerView: UIViewControllerRepresentable {
    let control: ScannerControl
    let onCode: (String) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> QRScannerController {
        let controller = QRScannerController()
        controller.delegate = context.coordinator
        control.controller = controller
        return controller
    }

    func updateUIViewController(_ uiViewController: QRScannerController, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, QRScannerControllerDelegate {
        var parent: QRScannerView

        init(_ parent: QRScannerView) {
            self.parent = parent
        }

        func scanner(_ scanner: QRScannerController, didScan code: String) {
            parent.onCode(code)
        }

        func scanner(_ scanner: QRScannerController, didFailWith error: QRScannerError) {
            parent.onError(error.localizedDescription)
        }
    }
}

/// 扫码连接电脑：对着桌面端 ZCode「远程控制」里的二维码扫一下即可。
/// 也支持手动粘贴链接（桌面端二维码旁边通常有“复制链接”）。
struct QRScannerScreen: View {
    /// 扫到合法的远控链接后回调，页面随即自行关闭。
    let onLink: (URL) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scannerControl = ScannerControl()
    @State private var cameraError: String?
    @State private var statusMessage: String?
    @State private var manualLink = ""
    @State private var showManualEntry = false

    var body: some View {
        NavigationStack {
            ZStack {
                QRScannerView(
                    control: scannerControl,
                    onCode: handleCode,
                    onError: { message in cameraError = message }
                )
                .ignoresSafeArea()

                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 3)
                    .frame(width: 240, height: 240)
                    .shadow(radius: 6)
            }
            .navigationTitle(tr("扫码连接电脑", "Scan to Connect"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("取消", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(showManualEntry ? tr("收起", "Hide") : tr("手动输入", "Enter Link")) {
                        withAnimation { showManualEntry.toggle() }
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomPanel
            }
            .alert(tr("无法使用相机", "Camera Unavailable"), isPresented: isCameraErrorPresented) {
                Button(tr("打开设置", "Open Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button(tr("取消", "Cancel"), role: .cancel) { dismiss() }
            } message: {
                Text(cameraError ?? "")
            }
        }
    }

    private var bottomPanel: some View {
        VStack(spacing: 12) {
            Text(tr("对准电脑端 ZCode「远程控制」里的二维码",
                    "Point at the QR code in ZCode desktop → Remote Control"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }

            if showManualEntry {
                HStack(spacing: 8) {
                    TextField("https://zcode.z.ai/remote/v4?sid=…", text: $manualLink)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(tr("粘贴", "Paste")) {
                        manualLink = UIPasteboard.general.string ?? ""
                    }
                    Button(tr("连接", "Connect"), action: connectManually)
                        .disabled(RemoteLink.normalize(manualLink) == nil)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private var isCameraErrorPresented: Binding<Bool> {
        Binding(
            get: { cameraError != nil },
            set: { if !$0 { cameraError = nil } }
        )
    }

    private func handleCode(_ code: String) {
        if let url = RemoteLink.normalize(code) {
            Haptics.success()
            onLink(url)
            dismiss()
        } else {
            Haptics.error()
            statusMessage = tr("这不是 ZCode 远控二维码，请在电脑端重新打开「远程控制」。",
                               "That isn't a ZCode remote-control code. Reopen Remote Control on your desktop.")
            // 稍等片刻再继续扫，避免同一个码被连续识别
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                scannerControl.resume()
            }
        }
    }

    private func connectManually() {
        guard let url = RemoteLink.normalize(manualLink) else { return }
        Haptics.success()
        onLink(url)
        dismiss()
    }
}
