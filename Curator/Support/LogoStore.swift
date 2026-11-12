import Foundation

// MARK: - 站点图标（favicon）本地缓存

//
// 位置：~/Library/Caches/Curator/logos/<host>.<ext>（可随缓存清空，不进资料库树）。
// 来源：收录时抓取自带的 favicon 直接落盘；列表可见时若缺失，按 /favicon.ico 惰性补抓（同域，无第三方）。
// 全部失败回退为字母徽标（视图层处理）——联网不是硬依赖。
// 魔数嗅探拒绝伪装成图片的 HTML 错误页。

final nonisolated class LogoStore: @unchecked Sendable {
    static let shared = LogoStore()

    let root: URL
    private let dataFetcher: (URL) async throws -> Data
    private let attemptedLock = NSLock()
    /// 本次会话已尝试过的 host（含失败）——同一 host 不重复出网（锁保护）
    private var attemptedThisSession = Set<String>()

    static func defaultRoot() -> URL {
        URL.cachesDirectory
            .appending(path: "Curator/logos", directoryHint: .isDirectory)
    }

    init(
        root: URL = LogoStore.defaultRoot(),
        dataFetcher: @escaping (URL) async throws -> Data = LogoStore.fetchData
    ) {
        self.root = root
        self.dataFetcher = dataFetcher
    }

    struct FetchError: Error {}

    static func fetchData(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 8 // 含重定向；大站 favicon 可达 200KB+，3s 偏紧
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        guard let http = response as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode), data.count <= 1_048_576 else { throw FetchError() } // 1MB 上限
        return data
    }

    // MARK: 文件名安全化

    /// host → 安全文件名：小写并仅保留 [a-z0-9.-]，其余折叠为 '_'。
    nonisolated static func sanitizedHost(_ host: String) -> String {
        let lowered = host.lowercased()
        var out = ""
        for char in lowered {
            if char.isLetter || char.isNumber || char == "." || char == "-" {
                out.append(char)
            } else {
                out.append("_")
            }
        }
        return out.isEmpty ? "unknown" : out
    }

    // MARK: 读（同步）

    /// 落盘/认账的最小字节数：真实 favicon 动辄数百字节，残片（如 4B 文本壳）
    /// 不算有效缓存——否则会永远挡住惰性补抓。
    private static let minimumValidBytes = 64

    func cachedLogoURL(host: String) -> URL? {
        let base = root.appending(path: Self.sanitizedHost(host))
        for ext in ["png", "ico", "jpg", "jpeg", "gif", "webp"] {
            let url = base.appendingPathExtension(ext)
            if let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int,
               size >= Self.minimumValidBytes
            {
                return url
            }
        }
        return nil
    }

    // MARK: 写

    /// 魔数 → 扩展名；白名单外返回 nil（伪装 HTML 直接弃用）。
    nonisolated static func sniffImageExtension(_ data: Data) -> String? {
        let bytes = [UInt8](data.prefix(16))
        guard bytes.count >= 4 else { return nil }
        switch bytes {
        case let b where b.starts(with: [0x89, 0x50, 0x4E, 0x47]): return "png"
        case let b where b.starts(with: [0x00, 0x00, 0x01, 0x00]): return "ico"
        case let b where b.starts(with: [0x47, 0x49, 0x46, 0x38]): return "gif" // GIF87a/89a
        case let b where b.starts(with: [0xFF, 0xD8, 0xFF]): return "jpg"
        case let b where b.starts(with: [0x52, 0x49, 0x46, 0x46]) && b.dropFirst(8).starts(with: [0x57, 0x45, 0x42, 0x50]):
            return "webp" // RIFF....WEBP
        default: return nil
        }
    }

    @discardableResult
    func store(host: String, data: Data) -> URL? {
        guard data.count >= Self.minimumValidBytes, let ext = Self.sniffImageExtension(data) else { return nil }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let base = root.appending(path: Self.sanitizedHost(host))
            // 同 host 只有一个 live 版本：先清掉旧扩展名再写
            for candidate in ["png", "ico", "jpg", "jpeg", "gif", "webp"] {
                let url = base.appendingPathExtension(candidate)
                if FileManager.default.fileExists(atPath: url.path) {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            let target = base.appendingPathExtension(ext)
            try data.write(to: target, options: .atomic)
            return target
        } catch {
            return nil
        }
    }

    // MARK: 惰性补抓（同域 /favicon.ico）

    func ensure(host: String) async -> URL? {
        if let cached = cachedLogoURL(host: host) {
            return cached
        }
        let normalized = host.lowercased()
        let alreadyAttempted = attemptedLock.withLock { !attemptedThisSession.insert(normalized).inserted }
        guard !alreadyAttempted, let url = URL(string: "https://\(normalized)/favicon.ico") else { return nil }
        do {
            let data = try await dataFetcher(url)
            return store(host: normalized, data: data)
        } catch {
            return nil
        }
    }
}
