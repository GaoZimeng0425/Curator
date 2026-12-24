import CoreImage
import Foundation

// MARK: - 配对二维码的图（FR1.4：CoreImage 零新增依赖；码里的文字由 remote-link 的 PairingCode 出）

nonisolated enum RemoteReadPairing {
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
