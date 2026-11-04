import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - 不透明引用与读取形态（C3 内部形状，entities.md source-of-truth）

/// C3 的不透明图片引用：对消费方只是字符串；u3 内部形如 "<uuid>.<ext>"。
/// 消费方不得解析其内部结构——目录布局是 u3 私有实现（C3 notes）。
struct ImageFileRef: Hashable {
    let raw: String
}

/// 读取面统一返回（FR7.1）：文件在 → resolved；缺失 → missing（消费方走占位）。
/// 为什么 enum 不用 Optional：缺失是一等呈现形态，且协议符合边（u4 要 URL?）
/// 由扩展处做 resolved↔URL、missing↔nil 的映射，内部读取路径不散布可选 URL。
enum ImageResolution {
    case resolved(URL)
    case missing
}

// MARK: - 写面错误

/// C3 挂点的错误面：u2 编排会把任何挂点报错统一映射成 invalidImage 呈现，
/// 这里只需要区分「输入不可解码」与「IO 故障」两类底因供留痕。
enum ImageStoreError: Error {
    /// 不可解码（BR3.1 前置校验拒绝——调用方按 AC1.4.3 呈现，零半成品）
    case undecodable
    /// 写盘失败（IO 层错误，带底因供 Pulse 留痕）
    case writeFailure(String)
}

// MARK: - C3 实现（W1 写面 / W2 读面）

/// 为什么 nonisolated：store 会被 u2 编排（主线程）与 u3 CaptureServer 的
/// 请求处理（Network 回调线程）两侧调用——纯文件 IO 不需要也不应绑定 actor。
final nonisolated class ImageStore {
    /// 扩展名封闭白名单（NFR4.6）：白名单外一律归一 .bin。
    /// ref 对消费方不透明，白名单挡的是「借扩展名注入路径/执行形态」的口子。
    static let allowedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tiff", "bmp", "avif",
    ]

    /// 缩略图最长边上限：280pt 列宽 @2x（DESIGN v5 瀑布流），收录时一次到位（Q2=A）。
    static let thumbnailMaxPixelSize = 560

    private let rootURL: URL
    private let thumbnailGenerator: (Data) -> Data?

    /// rootURL 可注入（测试临时目录）；默认 T4 落点
    /// `~/Library/Application Support/Curator/images/`。
    init(
        rootURL: URL = ImageStore.defaultRootURL(),
        thumbnailGenerator: @escaping (Data) -> Data? = ThumbnailGenerator.generate
    ) {
        self.rootURL = rootURL
        self.thumbnailGenerator = thumbnailGenerator
    }

    static func defaultRootURL() -> URL {
        // Application Support 解析失败（极端沙盒态）退回 ~/Library 兜底拼接——
        // 库根必须永远有值，「访达定位」入口不因目录解析失败而消失
        let applicationSupport = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support")
        return applicationSupport.appending(path: "Curator/images")
    }

    // MARK: 写面（BR3.1 原子落盘 / BR3.2 同步缩略图）

    /// W1 状态机的唯一入口：校验可解码 → 同卷临时文件 → rename 入库 → 同步缩略图。
    /// 缩略图任何失败都不回滚、不上抛（渐进不阻断，Q2=A/NFR5）。
    func store(_ bytes: Data, suggestedExt: String) throws -> String {
        guard Self.isDecodable(bytes) else {
            throw ImageStoreError.undecodable
        }
        try ensureDirectoryStructure()

        let ref = "\(UUID().uuidString).\(Self.normalizedExtension(suggestedExt))"
        let finalURL = originalDirectory.appending(path: ref)
        // 为什么临时文件放同一目录：rename 不跨卷才具备原子性（NFR4.5），
        // 任何失败路径都要清掉它——半写文件残留即契约红灯。
        let temporaryURL = originalDirectory.appending(path: ".tmp-\(UUID().uuidString)")
        do {
            try bytes.write(to: temporaryURL)
            if FileManager.default.fileExists(atPath: finalURL.path) {
                _ = try FileManager.default.replaceItemAt(finalURL, withItemAt: temporaryURL)
            } else {
                try FileManager.default.moveItem(at: temporaryURL, to: finalURL)
            }
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw ImageStoreError.writeFailure(String(describing: error))
        }

        if let thumbnailData = thumbnailGenerator(bytes) {
            // 缩略图写盘失败静默回落原图（BR3.2）——读取面兜底，收录不因此报错
            let thumbnailURL = thumbnailDirectory.appending(path: Self.thumbnailFileName(for: ref))
            try? thumbnailData.write(to: thumbnailURL, options: .atomic)
        }
        return ref
    }

    // MARK: 读取面（BR3.3 永不抛错，内部一律 ImageResolution）

    func resolve(_ ref: ImageFileRef) -> ImageResolution {
        guard let url = existingFile(named: ref.raw, in: originalDirectory) else {
            return .missing
        }
        return .resolved(url)
    }

    /// 缩略图在则缩略图；缺失/损坏回落原图；原图也缺失才 missing（FR7.1）。
    func thumbnail(_ ref: ImageFileRef) -> ImageResolution {
        if let url = existingFile(
            named: Self.thumbnailFileName(for: ref.raw), in: thumbnailDirectory
        ) {
            return .resolved(url)
        }
        return resolve(ref)
    }

    /// 「在访达中显示库目录」定位（AC2.5.2）：定位即幂等确保库根存在——
    /// 首个 store 之前访达入口就要可用；u4 只判 nil 隐藏入口，不拼路径。
    func libraryLocation() -> URL? {
        try? FileManager.default.createDirectory(
            at: rootURL, withIntermediateDirectories: true
        )
        return rootURL
    }

    // MARK: 私有

    private var originalDirectory: URL {
        rootURL.appending(path: "original")
    }

    private var thumbnailDirectory: URL {
        rootURL.appending(path: "thumbnails")
    }

    /// 缩略图统一重编码为 PNG，与原图扩展名解耦——同名不同目录的内部布局，
    /// 缩略图生成器换了编码格式也不动 ref 形态。
    private static func thumbnailFileName(for ref: String) -> String {
        let base = (ref as NSString).deletingPathExtension
        return "\(base).png"
    }

    private func ensureDirectoryStructure() throws {
        try FileManager.default.createDirectory(
            at: originalDirectory, withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: thumbnailDirectory, withIntermediateDirectories: true
        )
    }

    /// ref 是不可信输入（条目库字段）：拒绝任何路径形态（含 "/" 的名字一律 missing），
    /// 读取面因此永不抛错也永不越出库目录（BR3.3 + NFR4.6）。
    private func existingFile(named name: String, in directory: URL) -> URL? {
        guard !name.isEmpty, !name.contains("/") else { return nil }
        let url = directory.appending(path: name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// 小写化 + 去点前缀后对封闭白名单判界；界外归一 .bin（NFR4.6）。
    private static func normalizedExtension(_ suggestedExt: String) -> String {
        let normalized = suggestedExt
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return allowedExtensions.contains(normalized) ? normalized : "bin"
    }

    /// 解码校验（BR3.1 第一步）：CGImageSource 试解首帧，解不出即拒绝——
    /// 挡在写盘之前，库目录永远不收不可读字节（AC1.4.3 零半成品）。
    private static func isDecodable(_ bytes: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
        else { return false }
        return true
    }
}

// MARK: - 缩略图生成（ThumbnailGenerator，store 内联调用无独立生命周期）

/// 系统级解码重绘（T3）：CGImageSourceCreateThumbnailAtIndex 最长边 ≤560px；
/// 解码失败返回 nil 由 store 回落原图——缩略图路径永远碰不到原图完整性。
nonisolated enum ThumbnailGenerator {
    static func generate(_ bytes: Data) -> Data? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: ImageStore.thumbnailMaxPixelSize,
        ] as CFDictionary
        guard
            let source = CGImageSourceCreateWithData(bytes as CFData, nil),
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        else { return nil }
        let output = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                output, UTType.png.identifier as CFString, 1, nil
            )
        else { return nil }
        CGImageDestinationAddImage(destination, thumbnail, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

// MARK: - 契约符合边（fd R-02 形状钉死：写面 + 只读面同一实现）

/// 写面（原 u2 侧协议，随收录编排重写整体迁入此文件归口）：
/// bytes 入库返回不透明 ImageFileRef；挂点报错由编排映射上抛（AC1.4.3 无半成品）。
protocol ImageStoring {
    func store(_ bytes: Data, suggestedExt: String) throws -> String
}

/// 只读面（原 u4 消费方协议，随画廊退役迁入此文件归口）：
/// 不透明 ref → 本地文件 URL（resolved(URL)↔URL、missing↔nil 符合边适配）。
protocol ImageReading {
    func resolve(_ imageFileRef: String) -> URL?
    func thumbnailFileURL(for imageFileRef: String) -> URL?
    /// 库目录定位（「在访达中显示库目录」的锚）。
    func libraryLocation() -> URL?
}

extension ImageStore: ImageStoring {}

extension ImageStore: ImageReading {
    /// 符合边适配：resolved(URL)↔URL、missing↔nil——u4 消费方只见可选 URL 形状。
    func resolve(_ imageFileRef: String) -> URL? {
        switch resolve(ImageFileRef(raw: imageFileRef)) {
        case let .resolved(url): url
        case .missing: nil
        }
    }

    func thumbnailFileURL(for imageFileRef: String) -> URL? {
        switch thumbnail(ImageFileRef(raw: imageFileRef)) {
        case let .resolved(url): url
        case .missing: nil
        }
    }
}
