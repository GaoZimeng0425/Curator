@testable import Curator
import ImageIO
import UniformTypeIdentifiers
import XCTest

// MARK: - 图片合成样本（T7②：零真数据，全部测试内合成）

/// ImageFixtures：最小合法 PNG / 截断损坏 PNG / 大尺寸 PNG——
/// 用 CoreGraphics 现场生成而非硬编码字节串，样本合法性由系统编码器兜底。
enum ImageFixtures {
    static func pngData(width: Int, height: Int) -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        let output = NSMutableData()
        guard
            let ctx,
            let image = ctx.makeImage(),
            let destination = CGImageDestinationCreateWithData(
                output, UTType.png.identifier as CFString, 1, nil
            )
        else {
            fatalError("合成 PNG 样本失败——编码器兜底路径， fixture 契约保证可生成")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            fatalError("合成 PNG 样本失败——编码器兜底路径， fixture 契约保证可生成")
        }
        return output as Data
    }

    static var minimalPNG: Data {
        pngData(width: 1, height: 1)
    }

    /// 截断 PNG：魔数在、IDAT 不完整——CGImageSource 能认类型但解不出图（不可解码路径）。
    static var truncatedPNG: Data {
        pngData(width: 4, height: 4).prefix(12)
    }

    /// 远超 560px 上限的大图：缩略图降采样断言用（BR3.2 ≤560px）。
    static var oversizedPNG: Data {
        pngData(width: 1200, height: 800)
    }
}

// MARK: - 图片落盘（W1 原子写 / W2 读取面 / T7②）

/// 为什么 @MainActor：ImageStoring/ImageReading 两契约协议在主 target 默认隔离下
/// 是 MainActor 隔离的（u2/u4 消费面都在主线程）——经协议存续调用（existential）
/// 必须在主隔离域；ImageStore 本体 nonisolated，两侧都能调。
@MainActor final class ImageStoreTests: XCTestCase {
    private var root: URL!
    private var store: ImageStore!

    override func setUp() {
        super.setUp()
        root = FileManager.default.temporaryDirectory
            .appending(path: "curator-u3-\(UUID().uuidString)")
        store = ImageStore(rootURL: root)
    }

    override func tearDown() {
        // 临时目录即用即清（unit-test-instructions 前置约定）
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    private var originalDir: URL {
        root.appending(path: "original")
    }

    private var thumbnailsDir: URL {
        root.appending(path: "thumbnails")
    }

    private func fileCount(in directory: URL) -> Int {
        // 不过滤无扩展名文件：.tmp-<uuid> 残留恰好没有扩展名，
        // 按扩展名过滤会让零残留断言对半写残留失明；只排除 Finder 噪音文件。
        (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent != ".DS_Store" })?.count ?? 0
    }

    private func maxPixelSize(ofFileAt url: URL) -> Int? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return max(image.width, image.height)
    }

    /// BR3.1：store 成功后 original/ 落有可解码文件，返回不透明 ref（uuid.ext 形态）。
    func testStoreWritesDecodableOriginalFile() throws {
        let ref = try store.store(ImageFixtures.minimalPNG, suggestedExt: "png")

        XCTAssertFalse(ref.isEmpty)
        let originalFile = originalDir.appending(path: ref)
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: originalFile.path),
            "原件必须独立落盘（AC1.4.2）"
        )
        XCTAssertNotNil(
            maxPixelSize(ofFileAt: originalFile),
            "落盘文件必须可解码（BR3.1 校验过的同一字节）"
        )
    }

    /// NFR4.5 / AC1.4.3：不可解码输入抛错，目录零新文件、零临时残留。
    func testStoreUndecodableThrowsAndLeavesZeroFiles() throws {
        XCTAssertThrowsError(
            try store.store(ImageFixtures.truncatedPNG, suggestedExt: "png")
        )
        XCTAssertEqual(fileCount(in: originalDir), 0, "original/ 零新文件")
        XCTAssertEqual(fileCount(in: thumbnailsDir), 0, "thumbnails/ 零新文件")
        XCTAssertEqual(fileCount(in: root), 0, "库根零临时文件残留（.tmp- 不许漏）")
    }

    /// BR3.2：缩略图生成失败（注入替身返回 nil）store 仍成功，读取回落原图。
    func testStoreSucceedsWhenThumbnailGenerationFails() throws {
        let failingThumbnailStore = ImageStore(
            rootURL: root, thumbnailGenerator: { _ in nil }
        )

        let ref = try failingThumbnailStore.store(
            ImageFixtures.minimalPNG, suggestedExt: "png"
        )

        XCTAssertEqual(fileCount(in: originalDir), 1, "原图照常入库")
        XCTAssertEqual(fileCount(in: thumbnailsDir), 0)
        XCTAssertEqual(
            failingThumbnailStore.thumbnailFileURL(for: ref),
            failingThumbnailStore.resolve(ref),
            "缩略图缺失回落原图（渐进不阻断，NFR5）"
        )
    }

    /// BR3.2/BR3.3：缩略图在则给缩略图；被删后回落原图；原图也缺失才 missing。
    func testThumbnailFallsBackToOriginalThenMissing() throws {
        let ref = try store.store(ImageFixtures.oversizedPNG, suggestedExt: "png")

        let thumbnail = try XCTUnwrap(store.thumbnailFileURL(for: ref))
        XCTAssertNotEqual(thumbnail, store.resolve(ref), "有缩略图时不占用原图")
        XCTAssertNotNil(maxPixelSize(ofFileAt: thumbnail))

        try FileManager.default.removeItem(at: thumbnail)
        XCTAssertEqual(
            store.thumbnailFileURL(for: ref),
            store.resolve(ref),
            "缩略图缺失回落原图（BR3.2）"
        )

        try FileManager.default.removeItem(at: originalDir.appending(path: ref))
        XCTAssertNil(store.thumbnailFileURL(for: ref), "原图也缺失 → missing（FR7.1）")
        XCTAssertNil(store.resolve(ref))
    }

    /// BR3.3：读取面对任意 ref 永不抛错——未知 ref（含路径形态注入）一律 missing。
    func testResolveNeverThrowsForArbitraryRefs() {
        for hostileRef in ["does-not-exist.png", "../escape.bin", "/absolute/path.png", ""] {
            XCTAssertNil(store.resolve(hostileRef), "未知 ref \(hostileRef) 必须归 missing")
            XCTAssertNil(store.thumbnailFileURL(for: hostileRef))
        }
    }

    /// NFR4.6 封闭白名单：png/jpg/jpeg/gif/webp/heic/heif/tiff/bmp/avif 原样归一，
    /// 白名单外一律 .bin——ref 不透明，消费方无法借扩展名注入路径形态。
    func testSuggestedExtNormalizedAgainstClosedWhitelist() throws {
        let whitelist = [
            "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tiff", "bmp", "avif",
        ]
        for ext in whitelist {
            let ref = try store.store(ImageFixtures.minimalPNG, suggestedExt: ext)
            XCTAssertTrue(ref.hasSuffix(".\(ext)"), "白名单内 \(ext) 保持原扩展名: \(ref)")
        }
        // 大小写与点前缀只是书写差异，归一后仍在封闭集内；界外形态才落 .bin
        for ext in ["PNG", ".jpg"] {
            let ref = try store.store(ImageFixtures.minimalPNG, suggestedExt: ext)
            let normalized = ext == ".jpg" ? "jpg" : "png"
            XCTAssertTrue(
                ref.hasSuffix(".\(normalized)"),
                "书写差异 \(ext) 归一为 .\(normalized): \(ref)"
            )
        }
        for ext in ["exe", "svg?x=1"] {
            let ref = try store.store(ImageFixtures.minimalPNG, suggestedExt: ext)
            XCTAssertTrue(ref.hasSuffix(".bin"), "白名单外 \(ext) 必须归一 .bin: \(ref)")
        }
    }

    /// AC2.5.2：libraryLocation 非空——「在访达中显示库目录」的定位锚。
    func testLibraryLocationIsAvailable() {
        XCTAssertEqual(store.libraryLocation(), root)
    }

    /// BR3.2：缩略图最长边 ≤560px（280pt 列宽 @2x，DESIGN v5 瀑布流）。
    func testThumbnailCappedAt560Pixels() throws {
        let ref = try store.store(ImageFixtures.oversizedPNG, suggestedExt: "png")

        let thumbnail = try XCTUnwrap(store.thumbnailFileURL(for: ref))
        let maxSize = try XCTUnwrap(maxPixelSize(ofFileAt: thumbnail))
        XCTAssertLessThanOrEqual(maxSize, ImageStore.thumbnailMaxPixelSize)
    }

    /// fd R-02 符合形状钉死：同一实现既符合 u2 ImageStoring 写面、
    /// 又符合 u4 ImageReading 只读面（resolved(URL)↔URL、missing↔nil 符合边适配）。
    func testConformsToBothContractFaces() throws {
        let writingFace: any ImageStoring = store
        let readingFace: any ImageReading = store

        let ref = try writingFace.store(ImageFixtures.minimalPNG, suggestedExt: "png")
        XCTAssertEqual(readingFace.resolve(ref), originalDir.appending(path: ref))
        XCTAssertNotNil(readingFace.thumbnailFileURL(for: ref))
        XCTAssertNotNil(readingFace.libraryLocation())
        XCTAssertNil(readingFace.resolve("missing-ref.bin"), "missing ↔ nil 映射")
    }
}
