import AVFoundation
import UIKit

enum QRScannerError: Error, LocalizedError {
    case cameraUnavailable
    case permissionDenied
    case configurationFailed

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable:
            return tr("当前设备没有可用的相机。", "No camera is available on this device.")
        case .permissionDenied:
            return tr("\(AppIdentity.name) 没有相机权限，请在系统设置中开启后重试。",
                      "\(AppIdentity.name) has no camera access. Enable it in Settings and try again.")
        case .configurationFailed:
            return tr("相机启动失败，请重试。", "Failed to start the camera. Please try again.")
        }
    }
}

protocol QRScannerControllerDelegate: AnyObject {
    func scanner(_ scanner: QRScannerController, didScan code: String)
    func scanner(_ scanner: QRScannerController, didFailWith error: QRScannerError)
}

/// 相机取景 + 二维码识别。会话的启动 / 停止都放在后台队列，避免卡主线程。
final class QRScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    weak var delegate: QRScannerControllerDelegate?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.zcode.mobile.ios.scanner", qos: .userInitiated)
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var isConfigured = false
    private var hasDelivered = false
    private var needsRestartAfterBecomingActive = false

    init() {
        super.init(nibName: nil, bundle: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        previewLayer = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        requestAccessAndStart()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopRunning()
    }

    /// 识别到一个不合法的码之后，允许继续扫下一个。
    func resumeScanning() {
        hasDelivered = false
    }

    @objc
    private func appDidBecomeActive() {
        // 用户去系统设置里开了相机权限再回来：自动继续
        guard needsRestartAfterBecomingActive, isViewLoaded, view.window != nil else { return }
        needsRestartAfterBecomingActive = false
        requestAccessAndStart()
    }

    private func requestAccessAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                DispatchQueue.main.async {
                    if granted {
                        self.configureAndStart()
                    } else {
                        self.fail(.permissionDenied)
                    }
                }
            }
        default:
            fail(.permissionDenied)
        }
    }

    private func fail(_ error: QRScannerError) {
        needsRestartAfterBecomingActive = error == .permissionDenied
        delegate?.scanner(self, didFailWith: error)
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }

            if !self.isConfigured {
                guard let device = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input)
                else {
                    DispatchQueue.main.async { self.fail(.cameraUnavailable) }
                    return
                }

                let output = AVCaptureMetadataOutput()
                guard self.session.canAddOutput(output) else {
                    DispatchQueue.main.async { self.fail(.configurationFailed) }
                    return
                }

                self.session.beginConfiguration()
                self.session.sessionPreset = .high
                self.session.addInput(input)
                self.session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr]
                self.session.commitConfiguration()
                self.isConfigured = true
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func stopRunning() {
        sessionQueue.async { [session] in
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    // MARK: - AVCaptureMetadataOutputObjectsDelegate

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !hasDelivered,
              let code = metadataObjects
                .compactMap({ $0 as? AVMetadataMachineReadableCodeObject })
                .first(where: { $0.type == .qr })?
                .stringValue,
              !code.isEmpty
        else { return }
        hasDelivered = true
        delegate?.scanner(self, didScan: code)
    }
}
