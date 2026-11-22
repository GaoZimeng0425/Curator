import CoreImage
import Foundation

// MARK: - QR 配对载荷与生成（FR1.4：扫码对接，CoreImage 零新增依赖）

nonisolated enum RemoteReadPairing {
    /// QR 载荷唯一事实源：{v:1, host, port, token}——Android 端 ConnectionPayload
    /// 按同形解析（v 不认识即拒绝配对，留协议演进位）。
    static func payload(host: String, port: Int, token: String) -> String {
        let object: [String: Any] = ["v": 1, "host": host, "port": port, "token": token]
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// CIQRCodeGenerator 生成二维码位图；scale 放大点阵到可扫尺寸
    /// （生成器原生 27×27 级别，直接显示糊到扫不出）。
    static func qrImage(payload: String, scale: CGFloat = 8) -> CGImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        return context.createCGImage(transformed, from: transformed.extent)
    }
}
