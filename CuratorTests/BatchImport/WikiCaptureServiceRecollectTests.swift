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
/// whileExtracting 在「正在抓」的当口跑一段，用来看进行中的状态、或在等待期间改库。
@MainActor
private final class StubExtractor: ArticleExtracting {
    var responses: [String: ArticleExtraction] = [:]
    var isExtractionEnabled = true
    var whileExtracting: (@MainActor () async -> Void)?
    private(set) var requestedURLs: [URL] = []

    func extract(_ url: URL) async -> ArticleExtraction? {
        requestedURLs.append(url)
        await whileExtracting?()
        return isExtractionEnabled ? responses[url.absoluteString] : nil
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

    // MARK: 已有正文的重新拉取（2026-12-26 用户：「已经有正文的可以重新拉取」）

    /// 抓到新的先等点头：点头之前正文不动，点了才换；缺的元数据照补，已有的标题不换。
    func testRecollectAsksBeforeReplacingAnExistingBody() async throws {
        let item = try makeItem(title: "已有标题", body: "已有正文")
        let service = makeService()
        fetcher.responses[Self.page] = fullMetadata()
        extractor.responses[Self.page] = ArticleExtraction(title: "提取标题", body: "新抓到的正文，更长")

        let outcome = try await service.recollect(id: item.id)

        XCTAssertEqual(outcome, .awaitingConfirmation)
        XCTAssertNil(service.bodyFetches[item.id])
        let waiting = try XCTUnwrap(library.item(id: item.id))
        XCTAssertEqual(waiting.body, "已有正文", "没点头就不动")
        XCTAssertEqual(waiting.title, "已有标题")
        XCTAssertEqual(waiting.site, "示例站", "缺的元数据照补")
        let pending = try XCTUnwrap(service.pendingReplacements.first)
        XCTAssertEqual(pending.oldLength, 4)
        XCTAssertEqual(pending.newLength, 9)
        XCTAssertFalse(pending.keepsSummary)

        XCTAssertTrue(try service.confirmReplacement(id: item.id))
        XCTAssertEqual(library.item(id: item.id)?.body, "新抓到的正文，更长")
        XCTAssertTrue(service.pendingReplacements.isEmpty)
    }

    /// 选了「保留原来的」：正文不动，之后再点确认也换不了。
    func testDiscardedReplacementLeavesTheBodyAlone() async throws {
        let item = try makeItem(body: "已有正文")
        let service = makeService()
        extractor.responses[Self.page] = ArticleExtraction(title: nil, body: "新抓到的正文")
        _ = try await service.recollect(id: item.id)

        service.discardReplacement(id: item.id)

        XCTAssertFalse(try service.confirmReplacement(id: item.id))
        XCTAssertEqual(library.item(id: item.id)?.body, "已有正文")
    }

    /// GitHub 条目：只换 README，摘要留着；等点头期间摘要又被改过，以改过的为准。
    func testReplacingAReadmeKeepsTheLatestSummary() async throws {
        let item = try makeItem(body: "一句话:旧摘要\n\n---\n\n## README\n\n旧的说明")
        let service = makeService()
        fetcher.responses[Self.page] = readmeMetadata("## README\n\n> 简介\n\n新的说明")

        let outcome = try await service.recollect(id: item.id)
        XCTAssertEqual(outcome, .awaitingConfirmation)
        XCTAssertEqual(service.pendingReplacements.first?.keepsSummary, true)
        XCTAssertTrue(extractor.requestedURLs.isEmpty, "README 只能换成 README，不走离屏提取")

        _ = try library.patch(id: item.id, body: "一句话:新摘要\n\n---\n\n## README\n\n旧的说明")
        XCTAssertTrue(try service.confirmReplacement(id: item.id))
        XCTAssertEqual(
            library.item(id: item.id)?.body,
            "一句话:新摘要\n\n---\n\n## README\n\n> 简介\n\n新的说明"
        )
    }

    /// README 没取到（区块只剩简介那几行）或整个没给：不许拿来换，说清没拿到什么。
    func testRecollectRefusesAReadmeBlockWithoutContent() async throws {
        let body = "一句话:摘要\n\n---\n\n## README\n\n完整的说明"
        let item = try makeItem(body: body)
        let service = makeService()

        for metadata in [readmeMetadata("## README\n\n> GitHub 简介:x\n> a/b · ★ 1"), readmeMetadata(nil)] {
            fetcher.responses[Self.page] = metadata
            let outcome = try await service.recollect(id: item.id)

            XCTAssertEqual(outcome, .bodyUnavailable)
            XCTAssertEqual(service.bodyFetches[item.id], .failed(.blockMissing("README")))
            XCTAssertTrue(service.pendingReplacements.isEmpty)
            XCTAssertEqual(library.item(id: item.id)?.body, body)
        }
    }

    /// 没抓到：原来的正文不动，原因留着。
    func testFailedRefetchLeavesTheExistingBodyAlone() async throws {
        let item = try makeItem(body: "已有正文")
        let service = makeService()
        fetcher.failAll = true

        let outcome = try await service.recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyUnavailable)
        XCTAssertEqual(service.bodyFetches[item.id], .failed(.httpStatus(500)))
        XCTAssertEqual(library.item(id: item.id)?.body, "已有正文")
    }

    /// 抓到的和原来一样：不问，也不写盘。
    func testRefetchingTheSameBodyDoesNotAsk() async throws {
        let item = try makeItem(title: "标题", body: "已有正文") { $0.site = "站点" }
        let service = makeService()
        extractor.responses[Self.page] = ArticleExtraction(title: nil, body: "已有正文")
        var writes = 0
        library.onWrite = { writes += 1 }

        let outcome = try await service.recollect(id: item.id)

        XCTAssertEqual(outcome, .unchanged)
        XCTAssertTrue(service.pendingReplacements.isEmpty)
        XCTAssertEqual(writes, 0)
    }

    /// 只有摘要、没有原文：没有东西会被换掉，直接接在摘要后面。
    func testRecollectAppendsTheSourceWhenOnlyASummaryExists() async throws {
        let item = try makeItem(body: "一句话:摘要\n亮点:亮点")
        fetcher.responses[Self.page] = readmeMetadata("## README\n\n说明")
        let service = makeService()

        let outcome = try await service.recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyFilled)
        XCTAssertTrue(service.pendingReplacements.isEmpty)
        XCTAssertEqual(library.item(id: item.id)?.body, "一句话:摘要\n亮点:亮点\n\n---\n\n## README\n\n说明")
    }

    // MARK: 没抓到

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

    // MARK: 抓取状态（2026-12-26：「不知道是没生效还是失败了还是慢」）

    /// 抓的时候记「正在抓」，补上后清掉，不留痕。
    func testRecollectIsMarkedFetchingWhileRunningAndClearedWhenFilled() async throws {
        let item = try makeItem()
        let service = makeService()
        var wasFetching = false
        extractor.responses[Self.page] = ArticleExtraction(title: nil, body: Self.extractedBody)
        extractor.whileExtracting = { wasFetching = service.isFetchingBody(id: item.id) }

        XCTAssertNil(service.bodyFetches[item.id])
        _ = try await service.recollect(id: item.id)

        XCTAssertTrue(wasFetching)
        XCTAssertNil(service.bodyFetches[item.id], "补上了就不留状态")
    }

    /// 没抓到：原因留着；再点一次成功了，原因清掉。
    func testRecollectKeepsTheFailureReasonUntilARetrySucceeds() async throws {
        let item = try makeItem()
        let service = makeService()
        fetcher.failAll = true

        _ = try await service.recollect(id: item.id)
        XCTAssertEqual(service.bodyFetches[item.id], .failed(.httpStatus(500)), "说得出是网站报的错")

        fetcher.failAll = false
        _ = try await service.recollect(id: item.id)
        XCTAssertEqual(service.bodyFetches[item.id], .failed(.noArticle), "网站没报错，只是没认出正文")

        extractor.responses[Self.page] = ArticleExtraction(title: nil, body: Self.extractedBody)
        _ = try await service.recollect(id: item.id)
        XCTAssertNil(service.bodyFetches[item.id])
    }

    /// 设置里关了正文提取：原因是「关着」，不赖网站。
    func testRecollectReportsThatExtractionIsTurnedOff() async throws {
        let item = try makeItem()
        let service = makeService()
        extractor.isExtractionEnabled = false
        fetcher.failAll = true

        let outcome = try await service.recollect(id: item.id)

        XCTAssertEqual(outcome, .bodyUnavailable)
        XCTAssertEqual(service.bodyFetches[item.id], .failed(.extractionDisabled))
    }

    /// 正在抓的时候又点一次：不另起一次，先来的那次照常做完。
    func testRecollectDoesNotStartTwiceForTheSameItem() async throws {
        let item = try makeItem()
        let service = makeService()
        var second: RecollectOutcome?
        extractor.responses[Self.page] = ArticleExtraction(title: nil, body: Self.extractedBody)
        extractor.whileExtracting = { second = try? await service.recollect(id: item.id) }

        let first = try await service.recollect(id: item.id)

        XCTAssertEqual(second, .alreadyRunning)
        XCTAssertEqual(first, .bodyFilled)
        XCTAssertEqual(extractor.requestedURLs.count, 1)
    }

    /// 等的时候条目被删了：不留「正在抓」的状态。
    func testRecollectLeavesNoStatusWhenTheItemIsDeletedMeanwhile() async throws {
        let item = try makeItem()
        let service = makeService()
        let file = root.appending(path: item.path)
        extractor.whileExtracting = { [library] in
            try? FileManager.default.removeItem(at: file)
            library?.refresh()
        }

        let outcome = try await service.recollect(id: item.id)

        XCTAssertNil(outcome)
        XCTAssertNil(service.bodyFetches[item.id])
    }

    /// 收录后的后台抓取写同一份状态：抓的时候不能说「没抓到」，抓不到要留原因。
    func testBackgroundEnrichmentSharesTheSameStatus() async throws {
        let item = try makeItem()
        let service = makeService()
        var wasFetching = false
        extractor.whileExtracting = { wasFetching = service.isFetchingBody(id: item.id) }

        await service.enrichBody(id: item.id, url: Self.pageURL)

        XCTAssertTrue(wasFetching)
        XCTAssertEqual(service.bodyFetches[item.id], .failed(.noArticle))
    }

    /// 后台抓取等待期间正文已经被写上（详情页「编辑」、agent 的 update）：让位，不覆盖。
    func testBackgroundEnrichmentYieldsToABodyWrittenMeanwhile() async throws {
        let item = try makeItem()
        let service = makeService()
        extractor.responses[Self.page] = ArticleExtraction(title: nil, body: Self.extractedBody)
        extractor.whileExtracting = { [library] in _ = try? library?.patch(id: item.id, body: "刚写上的正文") }

        await service.enrichBody(id: item.id, url: Self.pageURL)

        XCTAssertEqual(
            library.item(id: item.id)?.body.trimmingCharacters(in: .whitespacesAndNewlines),
            "刚写上的正文"
        )
        XCTAssertNil(service.bodyFetches[item.id])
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

    /// 只带正文区块的抓取产物（GitHub / Product Hunt 那一路）
    private func readmeMetadata(_ body: String?) -> FetchedMetadata {
        FetchedMetadata(title: "a/b", siteName: "GitHub", faviconData: nil, body: body)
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
