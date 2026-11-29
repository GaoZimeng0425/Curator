@testable import Curator
import XCTest

// MARK: - 重新收集（对已在库的条目再走一遍收录：元数据只补空缺、正文为空才提取）

//
// 「重新收集」给没正文的条目补正文（2026-11-27 用户追加）。这里钉合并纪律：哪些字段只补空缺、
// 哪些字段一律不动、什么时候算补上。抓取与提取都是桩——零网络、零 WebView。

/// 抓取桩：可登记固定产物，或按开关抛错；记录每次收到的 URL。
/// 回放的产物一律不带 favicon——落条目时它会写进真实的图标缓存目录。
@MainActor
private final class StubFetcher: MetadataFetching {
    var responses: [String: FetchedMetadata] = [:]
    var failAll = false
    private(set) var requestedURLs: [URL] = []

    func fetch(_ url: URL) async throws -> FetchedMetadata {
        requestedURLs.append(url)
        if failAll {
            throw MetadataFetchError.httpStatus(500)
        }
        return responses[url.absoluteString] ?? FetchedMetadata(title: "抓到的标题", siteName: "示例站", faviconData: nil)
    }
}

/// 提取桩：按登记回放产物（没登记 = 提取失败回 nil）；记录每次收到的 URL。
@MainActor
private final class StubExtractor: ArticleExtracting {
    var responses: [String: ArticleExtraction] = [:]
    private(set) var requestedURLs: [URL] = []

    func extract(_ url: URL) async -> ArticleExtraction? {
        requestedURLs.append(url)
        return responses[url.absoluteString]
    }
}

private enum RecollectFixtureError: Error {
    case expectedCreated
}

@MainActor
final class WikiCaptureServiceRecollectTests: XCTestCase {
    private static let page = "https://example.com/post"
    private static let pageURL = URL(string: "https://example.com/post")!
    private static let videoPage = "https://www.bilibili.com/video/BV1GJ411x7h7"
    private static let shortLink = "https://b23.tv/abc123"
    private static let extractedBody = "提取出的正文"

    private var root: URL!
    private var library: WikiLibrary!
    private var fetcher: StubFetcher!
    private var extractor: StubExtractor!

    /// 覆写的 setUp 继承的是基类的非隔离（标不了 @MainActor，标了是编译错误），
    /// 而夹具属性都是主线程隔离的——所以用 async 版 setUp，建立夹具这一步回主线程做。
    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            root = FileManager.default.temporaryDirectory
                .appending(path: "curator-recollect-\(UUID().uuidString)", directoryHint: .isDirectory)
            library = WikiLibrary(root: root)
            fetcher = StubFetcher()
            extractor = StubExtractor()
        }
    }

    override func tearDown() async throws {
        await MainActor.run { _ = try? FileManager.default.removeItem(at: root) }
        try await super.tearDown()
    }

    // MARK: 补正文 / 补空缺

    /// 正文空 + 标题还是域名壳：正文补上，标题让位给抓到的标题（元数据优先于提取标题），
    /// 其余空缺一并补齐，并且是落盘的。
    func testRecollectFillsBodyAndPlaceholderTitleAndBlanks() async throws {
        let item = try makeItem()
        fetcher.responses[Self.page] = fullMetadata()
        extractor.responses[Self.page] = ArticleExtraction(title: "提取标题", body: Self.extractedBody)

        let outcome = try await makeService().recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyFilled)
        let recollected = try XCTUnwrap(library.item(id: item.id))
        XCTAssertEqual(recollected.body, Self.extractedBody)
        XCTAssertEqual(recollected.title, "抓到的标题", "域名壳标题让位：先轮到元数据标题")
        XCTAssertEqual(recollected.site, "示例站")
        XCTAssertEqual(recollected.description, "页面简介")
        XCTAssertEqual(recollected.cover, "https://example.com/cover.jpg")
        XCTAssertEqual(recollected.author, "某作者")
        XCTAssertEqual(recollected.duration, 630)
        XCTAssertEqual(recollected.path, item.path, "还是原来那个文件，不新建不搬动")
        // 落盘而非只改内存：另开一个资料库实例从盘上读。
        // 落盘时 codec 会给正文末尾补一个换行（全路径一致的既有口径），读回后按去掉首尾空白比较
        let reloaded = WikiLibrary(root: root, proposalStore: PendingProposalStore(fileURL: root.appending(path: "pending.jsonl")))
        reloaded.refresh()
        let onDisk = reloaded.item(id: item.id)
        XCTAssertEqual(onDisk?.title, "抓到的标题")
        XCTAssertEqual(onDisk?.body.trimmingCharacters(in: .whitespacesAndNewlines), Self.extractedBody)
    }

    /// 用户写过的字段一律不动：标题不是域名壳就不换，站点 / 描述 / 封面 / 作者 / 时长有值就保留，
    /// tags / 笔记 / 来源 / 星标原样；只有正文是空的，这一项该补。
    func testRecollectNeverOverridesUserWrittenFields() async throws {
        let item = try makeItem(title: "用户写的标题") { draft in
            draft.site = "我的站点"
            draft.description = "我的描述"
            draft.cover = "https://example.com/my-cover.jpg"
            draft.author = "我关注的作者"
            draft.duration = 42
            draft.tags = ["Dia/Develop"]
            draft.note = "我的笔记"
            draft.source = .sync
            draft.starred = true
        }
        fetcher.responses[Self.page] = fullMetadata()
        extractor.responses[Self.page] = ArticleExtraction(title: "提取标题", body: Self.extractedBody)

        let outcome = try await makeService().recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyFilled)
        let recollected = try XCTUnwrap(library.item(id: item.id))
        XCTAssertEqual(recollected.title, "用户写的标题", "不是域名壳：标题不换")
        XCTAssertEqual(recollected.site, "我的站点")
        XCTAssertEqual(recollected.description, "我的描述")
        XCTAssertEqual(recollected.cover, "https://example.com/my-cover.jpg")
        XCTAssertEqual(recollected.author, "我关注的作者")
        XCTAssertEqual(recollected.duration, 42)
        XCTAssertEqual(recollected.tags, ["Dia/Develop"])
        XCTAssertEqual(recollected.note, "我的笔记")
        XCTAssertEqual(recollected.source, .sync)
        XCTAssertTrue(recollected.starred)
        XCTAssertEqual(recollected.body, Self.extractedBody, "正文是空的：这一项该补")
    }

    /// 已有正文：不再提取、正文原样保留；缺的元数据照补。
    func testRecollectKeepsExistingBodyAndSkipsExtraction() async throws {
        let item = try makeItem(title: "已有标题", body: "已有正文")
        fetcher.responses[Self.page] = fullMetadata()
        extractor.responses[Self.page] = ArticleExtraction(title: "提取标题", body: "重复提取的正文")

        let outcome = try await makeService().recollect(id: item.id)

        XCTAssertEqual(outcome, .keptBody)
        XCTAssertTrue(extractor.requestedURLs.isEmpty, "正文在场就不该再提取")
        let recollected = try XCTUnwrap(library.item(id: item.id))
        XCTAssertEqual(recollected.body, "已有正文")
        XCTAssertEqual(recollected.title, "已有标题")
        XCTAssertEqual(recollected.site, "示例站", "正文不动，缺的元数据照补")
    }

    /// 提取失败（页面拒绝 / 太短 / 超时 → 回 nil）：仍是 bodyUnavailable，条目不编正文；缺的元数据照补。
    func testRecollectReportsBodyUnavailableWhenExtractionFails() async throws {
        let item = try makeItem()
        fetcher.responses[Self.page] = fullMetadata()

        let outcome = try await makeService().recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyUnavailable)
        XCTAssertEqual(extractor.requestedURLs, [Self.pageURL], "确实试过了")
        let recollected = try XCTUnwrap(library.item(id: item.id))
        XCTAssertEqual(recollected.body, "", "没抓到就不编")
        XCTAssertEqual(recollected.title, "抓到的标题", "正文没补上，元数据该补的照补")
    }

    /// 这个收录服务没有提取器：试都没得试，同样记 bodyUnavailable。
    func testRecollectReportsBodyUnavailableWithoutAnExtractor() async throws {
        let item = try makeItem()
        let service = WikiCaptureService(library: library, fetcher: fetcher)

        let outcome = try await service.recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyUnavailable)
        XCTAssertEqual(library.item(id: item.id)?.body, "")
    }

    /// B 站视频页本来就不抓正文：不起提取，结果记 notExtractable；元数据照补。
    func testRecollectIsNotExtractableForBilibiliVideoPages() async throws {
        let video = try makeItem(url: Self.videoPage, title: "www.bilibili.com")
        let short = try makeItem(url: Self.shortLink, title: "b23.tv")
        fetcher.responses[Self.videoPage] = FetchedMetadata(title: "视频标题", siteName: "bilibili.com", faviconData: nil)
        fetcher.responses[Self.shortLink] = FetchedMetadata(title: "短链标题", siteName: "bilibili.com", faviconData: nil)

        let videoOutcome = try await makeService().recollect(id: video.id)
        let shortOutcome = try await makeService().recollect(id: short.id)

        XCTAssertEqual(videoOutcome, .notExtractable)
        XCTAssertEqual(shortOutcome, .notExtractable, "b23 短链同理")
        XCTAssertTrue(extractor.requestedURLs.isEmpty, "视频页不该起离屏 WebView")
        XCTAssertEqual(library.item(id: video.id)?.title, "视频标题", "不抓正文，元数据照补")
        XCTAssertEqual(library.item(id: short.id)?.title, "短链标题")
    }

    /// 元数据抓取失败不算错：条目保留原样，正文照旧补上；域名壳标题这时轮到提取标题。
    func testRecollectFillsBodyEvenWhenMetadataFetchFails() async throws {
        let item = try makeItem()
        fetcher.failAll = true
        extractor.responses[Self.page] = ArticleExtraction(title: "提取标题", body: Self.extractedBody)

        let outcome = try await makeService().recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyFilled)
        let recollected = try XCTUnwrap(library.item(id: item.id))
        XCTAssertEqual(recollected.body, Self.extractedBody, "元数据失败不拖累补正文")
        XCTAssertEqual(recollected.title, "提取标题", "元数据没补上标题，才轮到提取标题")
        XCTAssertNil(recollected.site, "抓取失败：元数据一个字段都不补")
    }

    /// 返回 nil：条目不在库，或没有可重收的 http(s) 链接。两种情况都不该出网、不该提取，库里一条不动。
    func testRecollectReturnsNilForMissingItemOrUnusableLink() async throws {
        let noLink = try makeItem(url: nil, title: "手录条目")
        let localFile = try makeItem(url: "file:///Users/me/a.html", title: "本地文件")
        let internalPage = try makeItem(url: "dia://start", title: "浏览器内部页")

        for id in ["deadbeef", noLink.id, localFile.id, internalPage.id] {
            let outcome = try await makeService().recollect(id: id)
            XCTAssertNil(outcome, "不该重收：\(id)")
        }
        XCTAssertTrue(fetcher.requestedURLs.isEmpty, "不出网")
        XCTAssertTrue(extractor.requestedURLs.isEmpty, "不提取")
        XCTAssertEqual(library.items.count, 3, "库里一条不动")
    }

    // MARK: 收录载荷的 skipBodyExtraction

    /// skipBodyExtraction = true（批量收录的元数据模式）：提交后不派后台提取。
    /// 对照组不传（默认 false）：落库后后台提取并回填。等对照组补上再回头看——
    /// 要是 skip 那条也被派了提取，它的 Task 先入队，只会比对照组更早跑完。
    func testSkipBodyExtractionKeepsBackgroundExtractionAway() async throws {
        let controlURL = "https://example.com/control"
        extractor.responses[controlURL] = ArticleExtraction(title: nil, body: "对照组回填的正文")
        extractor.responses[Self.page] = ArticleExtraction(title: nil, body: "不该被回填的正文")
        let service = makeService(schedulesBackgroundExtraction: true)

        let skipped = try await submitCreated(service, value: Self.page, skipBodyExtraction: true)
        XCTAssertEqual(skipped.body, "", "提交即落库，不等提取")
        let control = try await submitCreated(service, value: controlURL, skipBodyExtraction: false)
        XCTAssertEqual(control.body, "")

        await waitUntil { self.library.item(id: control.id)?.body == "对照组回填的正文" }

        XCTAssertEqual(library.item(id: control.id)?.body, "对照组回填的正文", "默认口径：落库后后台提取并回填")
        XCTAssertEqual(library.item(id: skipped.id)?.body, "", "skipBodyExtraction：不派后台提取")
        XCTAssertEqual(extractor.requestedURLs, try [XCTUnwrap(URL(string: controlURL))], "提取器只被问过对照组那一条")
    }
}

// MARK: - 布景与辅助

extension WikiCaptureServiceRecollectTests {
    /// 建收录服务。默认关掉后台提取：单测里的回填一律经 recollect 直测，不赌 Task 什么时候起跑。
    private func makeService(schedulesBackgroundExtraction: Bool = false) -> WikiCaptureService {
        WikiCaptureService(
            library: library,
            fetcher: fetcher,
            articleExtractor: extractor,
            schedulesBackgroundExtraction: schedulesBackgroundExtraction
        )
    }

    /// 建一条库里的条目。默认是「收录时元数据失败」的形态：标题是域名壳占位、正文为空。
    private func makeItem(
        url: String? = "https://example.com/post",
        title: String = "example.com",
        body: String = "",
        configure: (inout WikiItem) -> Void = { _ in }
    ) throws -> WikiItem {
        let key = url ?? "无链接/\(title)"
        var draft = WikiItem(id: WikiID.derive(from: key), title: title, url: url, type: .article, body: body)
        configure(&draft)
        return try library.create(draft)
    }

    /// 一份字段带全的抓取产物（正文为 nil：重新收集的正文只认提取）
    private func fullMetadata() -> FetchedMetadata {
        FetchedMetadata(
            title: "抓到的标题",
            siteName: "示例站",
            faviconData: nil,
            description: "页面简介",
            coverURL: "https://example.com/cover.jpg",
            durationSeconds: 630,
            ownerName: "某作者"
        )
    }

    /// 提交并断言是新条目，返回落库后的那条
    private func submitCreated(_ service: WikiCaptureService, value: String, skipBodyExtraction: Bool) async throws -> WikiItem {
        let payload = CapturePayload(source: .url, value: value, skipBodyExtraction: skipBodyExtraction)
        guard case let .created(item, _) = try await service.submit(payload) else {
            throw RecollectFixtureError.expectedCreated
        }
        return item
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}
