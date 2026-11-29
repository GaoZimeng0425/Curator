import CoreImage
import SwiftUI

// MARK: - 二维码（CoreImage 生成；每个模块整数像素、不插值——扫码要的是硬边）

struct QRCodeImage: View {
    let content: String

    var body: some View {
        if let image = Self.render(content) {
            Image(decorative: image, scale: Design.Metrics.bilibiliQRCodeScale)
                .interpolation(.none)
        } else {
            Color.clear
        }
    }

    private static func render(_ content: String) -> CGImage? {
        guard
            let filter = CIFilter(name: "CIQRCodeGenerator"),
            let message = content.data(using: .utf8)
        else { return nil }
        filter.setValue(message, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        // 生成器每个模块 1 像素：先出原图，再最近邻放大到「每模块 N 像素」
        let side = Int(output.extent.width.rounded(.up))
        let pixels = side * Design.Metrics.bilibiliQRCodeModulePixels
        guard
            let code = CIContext().createCGImage(output, from: output.extent),
            let context = CGContext(
                data: nil,
                width: pixels,
                height: pixels,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .none
        context.draw(code, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        return context.makeImage()
    }
}
