import AppKit
import ImageIO
import Kingfisher
import UniformTypeIdentifiers

// MARK: - 取原图（看大图用：不缩、不裁）

//
// 下载与内存 / 磁盘缓存照旧交给 Kingfisher；这里只换掉它的解码：缓存存原始字节，
// 解码在 Kingfisher 的后台队列做完，主线程拿到就能直接画。

protocol OriginalImageLoading {
    /// 原图；取不到或解不开就抛错。同一地址可以反复要（重试 = 再要一次）
    func image(at url: URL) async throws -> NSImage
}

struct OriginalImageLoader: OriginalImageLoading {
    func image(at url: URL) async throws -> NSImage {
        let source: Kingfisher.Source = url.isFileURL
            ? .provider(LocalFileImageDataProvider(fileURL: url))
            : .network(url)
        let coder = OriginalImageCoder()
        return try await KingfisherManager.shared
            .retrieveImage(with: source, options: [.processor(coder), .cacheSerializer(coder)])
            .image
    }
}

/// 原始字节 ↔ 图。位图按拍摄方向摆正、按原尺寸解开；GIF 留着全部帧；SVG 按足够放大的尺寸画成位图
nonisolated struct OriginalImageCoder: ImageProcessor, CacheSerializer {
    let identifier = "curator.original-image"

    /// 显卡纹理的边长上限：超过它的图画不出来，只有这种图会缩到上限
    static let maximumPixels = 16384
    /// SVG 没有「原尺寸」，长边画成这么多像素
    static let vectorPixels: CGFloat = 4096

    func process(item: ImageProcessItem, options _: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
        switch item {
        case let .image(image): image
        case let .data(data): Self.decode(data)
        }
    }

    func data(with _: KFCrossPlatformImage, original: Data?) -> Data? {
        original
    }

    func image(with data: Data, options _: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
        Self.decode(data)
    }

    static func decode(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else {
            return NSImage(data: data).flatMap(rasterized)
        }
        if CGImageSourceGetCount(source) > 1, CGImageSourceGetType(source) as String? == UTType.gif.identifier {
            return NSImage(data: data)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixels,
        ]
        let primary = CGImageSourceGetPrimaryImageIndex(source)
        return CGImageSourceCreateThumbnailAtIndex(source, primary, options as CFDictionary)
            .map { NSImage(cgImage: $0, size: CGSize(width: $0.width, height: $0.height)) }
    }

    private static func rasterized(_ vector: NSImage) -> NSImage? {
        let longest = max(vector.size.width, vector.size.height)
        guard longest > 0 else { return nil }
        let scale = vectorPixels / longest
        let size = CGSize(width: (vector.size.width * scale).rounded(), height: (vector.size.height * scale).rounded())
        guard
            size.width >= 1, size.height >= 1,
            let context = CGContext(
                data: nil,
                width: Int(size.width),
                height: Int(size.height),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        vector.draw(in: CGRect(origin: .zero, size: size))
        return context.makeImage().map { NSImage(cgImage: $0, size: size) }
    }
}
