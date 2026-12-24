import CryptoKit
import Foundation

// MARK: - 卡片图源解析（网格卡片的「图片地址」从哪来）

//
// 图片本身的下载 / 缩图 / 内存 + 磁盘缓存交给 LoadingImage（底下是 Kingfisher）；
// 这里只负责 Kingfisher 不管的那一步：没有现成图片地址的条目，读页面 head 找预览图声明
// （og:image 等，见 HeadMetadataParser.previewImageURL），把「页面 → 图片地址」记下来。
// 记录位置：~/Library/Caches/Curator/preview-urls/<sha256>（内容 = 图片地址；空文件 = 页面没有预览图）。
// 无图 / 抓取失败：7 天内不再读这个页面；并发封顶 4 个页面，滚得再快也不会对外打出几十个请求。

/// 卡片图源。优先级：本地图片（image）> 封面（cover）> 页面声明的预览图。
nonisolated enum PreviewSource: Hashable, Sendable {
    /// 资料库里的本地图片（images/<id>.<ext>）
    case file(URL)
    /// 封面图地址（frontmatter cover）
    case image(URL)
    /// 页面：先读 head 找 og:image 等
    case page(URL)

    static func forItem(image: URL?, cover: String?, page: URL?) -> PreviewSource? {
        if let image {
            return .file(image)
        }
        if let cover = cover.flatMap(URL.init(string:)) {
            return .image(cover)
        }
        return page.map(PreviewSource.page)
    }
}

nonisolated protocol PreviewPageFetching: Sendable {
    /// 页面声明的预览图地址；页面没有声明返回 nil，网络 / HTTP 失败抛错
    func previewImageURL(for page: URL) async throws -> URL?
}

/// 读页面 head 的出网点。不复用 MetadataFetcher.get：那条路径在主线程上逐字节读流（收录偶发可以），
/// 网格滚动时会并发几十次，必须整个离开主线程。策略对齐：GET-only、两层超时、字节封顶、禁缓存。
nonisolated struct PreviewPageFetcher: PreviewPageFetching {
    static let htmlByteCap = 4 * 1024 * 1024

    private let session: URLSession

    init(session: URLSession = URLSession(configuration: PreviewPageFetcher.makeSessionConfiguration())) {
        self.session = session
    }

    /// 与收录抓取同口径：请求级 8s、资源级 15s、不读写 HTTP 缓存（结果自己落盘）
    static func makeSessionConfiguration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 15
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return config
    }

    func previewImageURL(for page: URL) async throws -> URL? {
        var request = URLRequest(url: page)
        request.httpMethod = "GET"
        let (data, response) = try await session.data(for: request)
        guard
            let http = response as? HTTPURLResponse,
            (200 ..< 300).contains(http.statusCode)
        else { throw URLError(.badServerResponse) }
        guard data.count <= Self.htmlByteCap else { throw URLError(.dataLengthExceedsMaximum) }
        // swiftlint:disable:next optional_data_string_conversion
        let head = HeadMetadataParser.headRegion(of: String(decoding: data, as: UTF8.self))
        return HeadMetadataParser.previewImageURL(in: head, page: page)
    }
}

actor PreviewImageResolver {
    static let shared = PreviewImageResolver()

    static let missTTL: TimeInterval = 7 * 24 * 3600
    static let maxConcurrentFetches = 4

    let root: URL
    private let fetcher: any PreviewPageFetching
    private var inFlight: [String: Task<URL?, Never>] = [:]
    private var activeFetches = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    static func defaultRoot() -> URL {
        URL.cachesDirectory.appending(path: "Curator/preview-urls", directoryHint: .isDirectory)
    }

    init(root: URL = PreviewImageResolver.defaultRoot(), fetcher: any PreviewPageFetching = PreviewPageFetcher()) {
        self.root = root
        self.fetcher = fetcher
    }

    nonisolated static func key(for page: URL) -> String {
        SHA256.hash(data: Data(page.absoluteString.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    // MARK: 记录读写

    private enum Record {
        case image(URL)
        case recentMiss
        case unknown
    }

    private func recordURL(key: String) -> URL {
        root.appending(path: key)
    }

    private func record(key: String) -> Record {
        let file = recordURL(key: key)
        guard let data = FileManager.default.contents(atPath: file.path) else { return .unknown }
        guard data.isEmpty else {
            // swiftlint:disable:next optional_data_string_conversion
            return URL(string: String(decoding: data, as: UTF8.self)).map(Record.image) ?? .unknown
        }
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        guard
            let modified = attributes?[.modificationDate] as? Date,
            Date().timeIntervalSince(modified) < Self.missTTL
        else { return .unknown }
        return .recentMiss
    }

    private func write(key: String, imageURL: URL?) {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let data = imageURL.map { Data($0.absoluteString.utf8) } ?? Data()
        try? data.write(to: recordURL(key: key), options: .atomic)
    }

    // MARK: 解析

    /// 页面的预览图地址；没有 / 失败返回 nil。同一页面并发请求合并为一次；
    /// 排队在调用方任务里进行：卡片滚出屏幕（.task 取消）时，排到了也不再出网。
    func imageURL(forPage page: URL) async -> URL? {
        let key = Self.key(for: page)
        switch record(key: key) {
        case let .image(url): return url
        case .recentMiss: return nil
        case .unknown: break
        }
        if let running = inFlight[key] {
            return await running.value
        }
        await acquireSlot()
        defer { releaseSlot() }
        if Task.isCancelled {
            return nil
        }
        // 排队期间别人可能已解析完
        if case let .image(url) = record(key: key) {
            return url
        }
        if let running = inFlight[key] {
            return await running.value
        }
        let task = Task { await self.resolve(page: page, key: key) }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    private func resolve(page: URL, key: String) async -> URL? {
        // 页面没有声明与抓取失败同样记空：7 天内不再读这个页面
        let found: URL? = await (try? fetcher.previewImageURL(for: page)) ?? nil
        write(key: key, imageURL: found)
        return found
    }

    // MARK: 并发闸门

    private func acquireSlot() async {
        if activeFetches < Self.maxConcurrentFetches {
            activeFetches += 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func releaseSlot() {
        if waiters.isEmpty {
            activeFetches -= 1
        } else {
            // 名额直接转交给排队者，计数不变
            waiters.removeFirst().resume()
        }
    }
}
