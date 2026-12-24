import AppKit
@testable import Curator
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// 看大图的解码口径：原尺寸、摆正方向、GIF 留全部帧、SVG 够清楚
final class OriginalImageCoderTests: XCTestCase {
    func testPhotoKeepsFullSizeAndStandsUpright() throws {
        let data = try encoded(.jpeg, count: 1, properties: [kCGImagePropertyOrientation: 6])
        let image = try XCTUnwrap(OriginalImageCoder.decode(data))
        XCTAssertEqual(image.size, CGSize(width: 200, height: 400), "拍摄方向 6：400×200 的像素竖过来看，一个像素不少")
    }

    func testAnimatedGIFKeepsEveryFrame() throws {
        let data = try encoded(.gif, count: 3, properties: [:])
        let image = try XCTUnwrap(OriginalImageCoder.decode(data))
        let clip = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
        XCTAssertEqual(clip.value(forProperty: .frameCount) as? Int, 3)
    }

    func testVectorIsDrawnLargeEnoughToZoom() throws {
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100"><rect width="200" height="100"/></svg>"#
        let image = try XCTUnwrap(OriginalImageCoder.decode(Data(svg.utf8)))
        XCTAssertEqual(image.size, CGSize(width: 4096, height: 2048))
    }

    func testErrorPageIsNotAnImage() {
        XCTAssertNil(OriginalImageCoder.decode(Data("<html>404</html>".utf8)))
    }

    private func encoded(_ type: UTType, count: Int, properties: [CFString: Any]) throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        let frame = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let writer = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, count, nil))
        for _ in 0 ..< count {
            CGImageDestinationAddImage(writer, frame, properties as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        return data as Data
    }
}
