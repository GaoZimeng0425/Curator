@testable import Curator
import XCTest

// MARK: - App 内正文提取（URL 门控 / 结果解码 / 编排层补空缺合并）

// 测试契约 custom：写而不跑（AGENTS.md 测试纪律）。WebArticleExtractor 的
// WKWebView 加载需要真网络真页面，不在单测范围——这里钉门控/解码纯逻辑与
// WikiCaptureService 对提取结果的合并纪律（桩 extractor 注入）。

/// 提取产物 fixture（与 extractor-bundle.js 的 JSON 形状对齐）。
/// 注意正文里引号不能紧跟 `#`（`"#`/`"##` 会撞原始串闭界符）：标题放段后。
private let extractedJSONFixture = #"{"title":"提取标题","body":"段落在前……\n\n## 小节\n\n正文若干行","faviconUrl":"https://example.com/favicon.ico"}"#

// MARK: 纯逻辑

final class ArticleExtractorLogicTests: XCTestCase {
    // MARK: URL 门控

    func testShouldExtractGatesSchemeAndBilibili() throws {
        // http(s) 通行
        XCTAssertTrue(try ArticleExtractorLogic.shouldExtract(XCTUnwrap(URL(string: "https://example.com/post"))))
        XCTAssertTrue(try ArticleExtractorLogic.shouldExtract(XCTUnwrap(URL(string: "http://example.com/"))))
        // 非 http(s) 不提取（file: 等本地载荷对离屏 WebView 无意义）
        XCTAssertFalse(try ArticleExtractorLogic.shouldExtract(XCTUnwrap(URL(string: "file:///Users/x/a.html"))))
        // B 站视频页跳过：已有 view API 专用补全路径，正文对视频条目无意义
        XCTAssertFalse(try ArticleExtractorLogic.shouldExtract(XCTUnwrap(URL(string: "https://www.bilibili.com/video/BV1GJ411x7h7"))))
        XCTAssertFalse(try ArticleExtractorLogic.shouldExtract(XCTUnwrap(URL(string: "https://www.bilibili.com/video/av170001"))))
        XCTAssertFalse(try ArticleExtractorLogic.shouldExtract(XCTUnwrap(URL(string: "https://b23.tv/abc123"))))
        // B 站非视频页（专栏 read）不在视频路径上，照常提取
        XCTAssertTrue(try ArticleExtractorLogic.shouldExtract(XCTUnwrap(URL(string: "https://www.bilibili.com/read/cv12345"))))
    }

    // MARK: 结果解码

    func testDecodeValidJSON() {
        let extraction = ArticleExtractorLogic.decode(extractedJSONFixture)
        XCTAssertEqual(extraction?.title, "提取标题")
        XCTAssertEqual(extraction?.body, "段落在前……\n\n## 小节\n\n正文若干行")
    }

    func testDecodeRejectsMissingOrEmptyBody() {
        // body=null：Readability 拒绝/64 字下限/守卫超时（判定在 JS 侧同源完成）
        XCTAssertNil(ArticleExtractorLogic.decode(#"{"title":"t","body":null}"#))
        XCTAssertNil(ArticleExtractorLogic.decode(#"{"title":"t","body":"  "}"#))
        // 非字符串载荷（NSNull / 数值）与坏 JSON 一律 nil
        XCTAssertNil(ArticleExtractorLogic.decode(NSNull()))
        XCTAssertNil(ArticleExtractorLogic.decode(42))
        XCTAssertNil(ArticleExtractorLogic.decode("not json"))
    }

    func testDecodeEmptyTitleBecomesNil() {
        let extraction = ArticleExtractorLogic.decode(#"{"title":"","body":"有正文"}"#)
        XCTAssertNil(extraction?.title)
        XCTAssertEqual(extraction?.body, "有正文")
    }

    // MARK: 开关默认值

    func testExtractionEnabledDefaultsToOn() throws {
        let suiteName = "article-extraction-tests-\(UUID().uuidString)"
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        suite.removePersistentDomain(forName: suiteName)
        defer { suite.removePersistentDomain(forName: suiteName) }
        // 没存过 = 默认开
        XCTAssertTrue(ArticleExtractorLogic.extractionEnabled(defaults: suite))
        suite.set(false, forKey: ArticleExtractorLogic.enabledDefaultsKey)
        XCTAssertFalse(ArticleExtractorLogic.extractionEnabled(defaults: suite))
        suite.set(true, forKey: ArticleExtractorLogic.enabledDefaultsKey)
        XCTAssertTrue(ArticleExtractorLogic.extractionEnabled(defaults: suite))
    }
}

// MARK: - 编排层合并纪律（桩 extractor + 桩 fetcher + 临时目录；后台回填语义）

//
// 2026-11-21 起 submit 不再同步提取（收录即收不等待），正文经 enrichBody 落库后回填。
// 服务一律 schedulesBackgroundExtraction: false 构造：后台任务不进单测，回填直测。

@MainActor final class WikiCaptureServiceExtractionTests: XCTestCase {
    /// 桩 extractor：按登记回放产物，记录每次收到的 URL（钉「不该提取的不提取」）。
    private final class StubExtractor: ArticleExtracting {
        var responses: [String: ArticleExtraction] = [:]
        private(set) var requestedURLs: [URL] = []

        func extract(_ url: URL) async -> ArticleExtraction? {
            requestedURLs.append(url)
            return responses[url.absoluteString]
        }
    }

    /// 桩 fetcher：可登记固定产物，或按开关抛 500（走 degraded 分支——404/410 会拒收，不适合这里）。
    private final class StubFetcher: MetadataFetching {
        var responses: [String: FetchedMetadata] = [:]
        var failAll = false

        func fetch(_ url: URL) async throws -> FetchedMetadata {
            if failAll {
                throw MetadataFetchError.httpStatus(500)
            }
            return responses[url.absoluteString]
                ?? FetchedMetadata(title: "通用标题", siteName: nil, faviconData: nil)
        }
    }

    private func makeLibrary() -> (WikiLibrary, URL) {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "curator-extraction-\(UUID().uuidString)")
        return (WikiLibrary(root: root), root)
    }

    /// 提交即落库不等待：submit 返回时正文仍空，回填后才填上；元数据成功时标题不越位。
    func testEnrichFillsBodyButNotTitleWhenMetadataSucceeded() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let extractor = StubExtractor()
        extractor.responses["https://example.com/post"] = ArticleExtraction(title: "提取标题", body: "提取出的正文")
        let service = WikiCaptureService(
            library: library, fetcher: StubFetcher(), articleExtractor: extractor,
            schedulesBackgroundExtraction: false
        )

        guard case let .created(item, degradedMetadata: degraded) = try await service.submit(
            CapturePayload(source: .url, value: "https://example.com/post")
        ) else { return XCTFail("应建条目") }
        XCTAssertFalse(degraded)
        XCTAssertEqual(item.body, "", "submit 返回时不等待提取（收录即收）")

        try await service.enrichBody(id: item.id, url: XCTUnwrap(URL(string: "https://example.com/post")))
        let enriched = library.item(id: item.id)
        XCTAssertEqual(enriched?.body, "提取出的正文")
        XCTAssertEqual(enriched?.title, "通用标题", "元数据成功时标题不轮到提取补")
    }

    /// 元数据失败（degraded，标题是域名壳）→ 回填把 body 与标题都补上。
    func testEnrichFillsTitleWhenMetadataDegraded() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let extractor = StubExtractor()
        extractor.responses["https://example.com/post"] = ArticleExtraction(title: "提取标题", body: "提取出的正文")
        let fetcher = StubFetcher()
        fetcher.failAll = true
        let service = WikiCaptureService(
            library: library, fetcher: fetcher, articleExtractor: extractor,
            schedulesBackgroundExtraction: false
        )

        guard case let .created(item, _) = try await service.submit(
            CapturePayload(source: .url, value: "https://example.com/post")
        ) else { return XCTFail("degraded 也应建条目") }
        XCTAssertEqual(item.title, "example.com", "元数据失败时标题是域名壳占位")

        try await service.enrichBody(id: item.id, url: XCTUnwrap(URL(string: "https://example.com/post")))
        let enriched = library.item(id: item.id)
        XCTAssertEqual(enriched?.body, "提取出的正文")
        XCTAssertEqual(enriched?.title, "提取标题")
    }

    /// 显式传入优先：payload 自带 body/title → 回填让位（body 非空直接返回）。
    func testExplicitBodyKeepsEnrichAway() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let extractor = StubExtractor()
        let service = WikiCaptureService(
            library: library, fetcher: StubFetcher(), articleExtractor: extractor,
            schedulesBackgroundExtraction: false
        )

        guard case let .created(item, _) = try await service.submit(
            CapturePayload(source: .url, value: "https://example.com/post", body: "显式正文", title: "显式标题")
        ) else { return XCTFail("应建条目") }
        try await service.enrichBody(id: item.id, url: XCTUnwrap(URL(string: "https://example.com/post")))
        let enriched = library.item(id: item.id)
        XCTAssertEqual(enriched?.body, "显式正文")
        XCTAssertEqual(enriched?.title, "显式标题")
        XCTAssertTrue(extractor.requestedURLs.isEmpty, "显式正文在场时不该再提取")
    }

    /// GitHub README 走元数据口径：metadata.body 在场 → 回填让位（优先级高于离屏提取）。
    func testMetadataBodyKeepsEnrichAway() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let fetcher = StubFetcher()
        fetcher.responses["https://example.com/readme"] = FetchedMetadata(
            title: "README 标题", siteName: nil, faviconData: nil, body: "README 正文"
        )
        let extractor = StubExtractor()
        let service = WikiCaptureService(
            library: library, fetcher: fetcher, articleExtractor: extractor,
            schedulesBackgroundExtraction: false
        )

        guard case let .created(item, _) = try await service.submit(
            CapturePayload(source: .url, value: "https://example.com/readme")
        ) else { return XCTFail("应建条目") }
        try await service.enrichBody(id: item.id, url: XCTUnwrap(URL(string: "https://example.com/readme")))
        XCTAssertEqual(library.item(id: item.id)?.body, "README 正文")
        XCTAssertTrue(extractor.requestedURLs.isEmpty, "元数据已带正文时不该再提取")
    }

    /// B 站视频页门控：不发起提取（view API 专用路径已补全）。
    func testBilibiliVideoSkipsExtraction() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let fetcher = StubFetcher()
        fetcher.responses["https://www.bilibili.com/video/BV1GJ411x7h7"] = FetchedMetadata(
            title: "视频标题", siteName: "bilibili.com", faviconData: nil,
            canonicalURL: "https://www.bilibili.com/video/BV1GJ411x7h7"
        )
        let extractor = StubExtractor()
        let service = WikiCaptureService(
            library: library, fetcher: fetcher, articleExtractor: extractor,
            schedulesBackgroundExtraction: false
        )

        guard case let .created(item, _) = try await service.submit(
            CapturePayload(source: .url, value: "https://www.bilibili.com/video/BV1GJ411x7h7")
        ) else { return XCTFail("应建条目") }
        try await service.enrichBody(id: item.id, url: XCTUnwrap(URL(string: "https://www.bilibili.com/video/BV1GJ411x7h7")))
        XCTAssertTrue(extractor.requestedURLs.isEmpty, "B 站视频页不该提取（页面级门控兜底）")
    }

    /// 提取返回 nil（超时/降级）→ 条目照常保持链接形态，不算失败。
    func testNilExtractionLeavesLinkItemIntact() async throws {
        let (library, root) = makeLibrary()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = WikiCaptureService(
            library: library, fetcher: StubFetcher(), articleExtractor: StubExtractor(),
            schedulesBackgroundExtraction: false
        )

        guard case let .created(item, degradedMetadata: degraded) = try await service.submit(
            CapturePayload(source: .url, value: "https://example.com/shell")
        ) else { return XCTFail("提取失败也应建条目") }
        try await service.enrichBody(id: item.id, url: XCTUnwrap(URL(string: "https://example.com/shell")))
        XCTAssertEqual(library.item(id: item.id)?.body, "")
        XCTAssertFalse(degraded, "提取缺失不是元数据降级")
    }
}
