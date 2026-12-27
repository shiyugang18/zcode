import PhotosUI
import SwiftUI
import UIKit
import ZCodeRemoteCore

/// 让 SwiftUI 侧能命令正在展示的扫描控制器（识别到无效码后恢复继续扫）。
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

/// 1:1 复刻 Zcode Mobile 扫码界面：
/// 全屏相机画面 + 顶部左侧圆形关闭/居中胶囊标题 + 青色细框与白色四角加粗取景框及动态青光扫描线 + 居中提示文案 + 底部双层磨砂「从相册选择二维码」胶囊按钮。
struct QRScannerScreen: View {
    let onLink: (URL) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scannerControl = ScannerControl()
    @State private var cameraError: String?
    @State private var statusMessage: String?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isDecodingPhoto = false
    @State private var scanLineAtBottom = false

    private let frameSize: CGFloat = 264

    var body: some View {
        ZStack {
            QRScannerView(
                control: scannerControl,
                onCode: handleCode,
                onError: { cameraError = $0 }
            )
            .ignoresSafeArea()

            // 轻微四周暗角，增强白字与扫描框在亮背景上的可读性，同时保持画面通透
            RadialGradient(
                colors: [Color.clear, Color.black.opacity(0.32)],
                center: .center,
                startRadius: 110,
                endRadius: 460
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                    .padding(.top, 10)

                Spacer(minLength: 24)

                scanReticle

                instructionBlock
                    .padding(.top, 26)

                if let statusMessage {
                    statusPill(statusMessage)
                        .padding(.top, 14)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                Spacer(minLength: 24)

                photosPickerPill
                    .padding(.bottom, 22)
            }
            .padding(.horizontal, 18)
        }
        .animation(.easeInOut(duration: 0.2), value: statusMessage)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                scanLineAtBottom = true
            }
        }
        .alert(tr("无法使用相机", "Camera Unavailable"), isPresented: isCameraErrorPresented) {
            Button(tr("打开设置", "Open Settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button(tr("稍后再说", "Later"), role: .cancel) {}
        } message: {
            Text(cameraError ?? "")
        }
        .onChange(of: selectedPhoto) { item in
            importPhoto(item)
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - 顶部关闭按钮 + 居中胶囊标题

    private var topBar: some View {
        ZStack {
            Text(tr("扫描连接二维码", "Scan connection code"))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .frame(height: 42)
                .background(.ultraThinMaterial, in: Capsule())
                .background(Color.black.opacity(0.34), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
                )

            HStack {
                Button {
                    Haptics.tap()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(.ultraThinMaterial, in: Circle())
                        .background(Color.black.opacity(0.34), in: Circle())
                        .overlay(
                            Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("关闭", "Close"))

                Spacer()
            }
        }
    }

    // MARK: - 取景框（青色细框 + 白色四角粗括号 + 动态青光扫描线）

    private var scanReticle: some View {
        ZStack {
            // 青色细外框
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.cyan.opacity(0.85), lineWidth: 1.5)

            // 白色四角加粗括号
            ScannerCornersShape(cornerLength: 36, cornerRadius: 14)
                .stroke(
                    Color.white,
                    style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                )

            // 动态发光青色扫描线
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            Theme.cyan.opacity(0),
                            Theme.cyan.opacity(0.95),
                            Color(red: 0.70, green: 0.96, blue: 1.0),
                            Theme.cyan.opacity(0.95),
                            Theme.cyan.opacity(0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: frameSize - 26, height: 2.5)
                .shadow(color: Theme.cyan.opacity(0.9), radius: 8, y: 0)
                .shadow(color: Theme.cyan.opacity(0.55), radius: 16, y: 0)
                .offset(y: scanLineAtBottom ? (frameSize / 2 - 22) : -(frameSize / 2 - 22))
        }
        .frame(width: frameSize, height: frameSize)
        .allowsHitTesting(false)
    }

    // MARK: - 中部引导文案

    private var instructionBlock: some View {
        VStack(spacing: 8) {
            Text(tr("对准电脑上的 ZCode 二维码", "Point at the ZCode QR\ncode on your computer"))
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(0.45), radius: 6, y: 2)

            Text(tr("扫描后会自动填入连接信息并进入工作区。",
                    "The app fills in the details and connects\nafter scanning."))
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(.white.opacity(0.80))
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(0.45), radius: 5, y: 1)
        }
        .padding(.horizontal, 12)
    }

    private func statusPill(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Color.black.opacity(0.45), in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.orange.opacity(0.4), lineWidth: 1)
        )
    }

    // MARK: - 底部双层磨砂相册导入胶囊按钮

    private var photosPickerPill: some View {
        PhotosPicker(selection: $selectedPhoto, matching: .images) {
            HStack(spacing: 9) {
                if isDecodingPhoto {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.85)
                } else {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                }
                Text(tr("从相册选择二维码", "Choose a QR code from Photos"))
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 22)
            .frame(height: 46)
            .background(Color.black.opacity(0.26), in: Capsule())
            .overlay(
                Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
            )
            .padding(6)
            .background(.ultraThinMaterial, in: Capsule())
            .background(Color.black.opacity(0.28), in: Capsule())
            .overlay(
                Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(isDecodingPhoto)
    }

    // MARK: - 扫码与相册解析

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
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                scannerControl.resume()
            }
        }
    }

    private func importPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        isDecodingPhoto = true
        statusMessage = nil
        Task { @MainActor in
            let data = try? await item.loadTransferable(type: Data.self)
            var code: String?
            if let data {
                code = await QRDecoder.decode(data)
            }
            isDecodingPhoto = false
            selectedPhoto = nil
            if let code {
                handleCode(code)
            } else {
                Haptics.error()
                statusMessage = tr("这张照片里没有识别到二维码，换一张试试。",
                                   "No QR code was found in that photo. Try another one.")
            }
        }
    }
}

/// 扫描框四角加粗圆角括号
private struct ScannerCornersShape: Shape {
    let cornerLength: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let l = cornerLength
        let r = cornerRadius

        // 左上
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + r, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))

        // 右上
        path.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + r),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))

        // 右下
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - r, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))

        // 左下
        path.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - r),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))

        return path
    }
}
