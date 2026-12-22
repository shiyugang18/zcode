import PhotosUI
import Vision

/// 从图片里识别二维码。用 Vision，全部在设备上完成，不上传任何东西。
enum QRDecoder {
    static func decode(_ item: PhotosPickerItem) async -> String? {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
        return await decode(data)
    }

    static func decode(_ data: Data) async -> String? {
        // 识别是同步的阻塞调用，放到后台线程，别卡住界面
        await Task.detached(priority: .userInitiated) {
            let request = VNDetectBarcodesRequest()
            request.symbologies = [.qr]
            do {
                try VNImageRequestHandler(data: data, options: [:]).perform([request])
                return (request.results ?? []).compactMap(\.payloadStringValue).first { !$0.isEmpty }
            } catch {
                return nil
            }
        }.value
    }
}
