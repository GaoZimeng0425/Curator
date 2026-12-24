@testable import Curator
import XCTest

// MARK: - 收录落点规则（公众号文章直接进「微信文章」；桩 fetcher + 临时目录）

//
// 2026-12-02 用户裁决：库里建顶级目录「微信文章」，公众号文章都收进去，以后新收的也直接进这里、不进待整理。
// 这里钉四件事：① 判定只认域 mp.weixin.qq.com；② 显式指定的目录优先；③ 目录不在了就照旧进待整理、不替人重建；
// ④ 所有收录渠道都汇在 WikiCaptureService.submit 一处——规则经它走一遍，渠道就都覆盖到了。

@MainActor
final class CaptureRoutingTests: XCTestCase {
    /// 桩 fetcher：回固定产物
    private final class StubFetcher: MetadataFetching {
        func fetch(_ url: URL) async throws -> FetchedMetadata {
            FetchedMetadata(title: "抓到的标题", siteName: "mp.weixin.qq.com", faviconData: nil)
        }
    }

    /// 公众号文章链接的两种真实形态：短路径、带查询串
    private let shortForm = "https://mp.weixin.qq.com/s/AbCdEf123456"
    private let queryForm = "https://mp.weixin.qq.com/s?__biz=MzA%3D&mid=2650000000&idx=1&sn=0123456789abcdef"

    private var root: URL!
    private var library: WikiLibrary!
    private var service: WikiCaptureService!

    /// 覆写的 setUp 继承基类的非隔离（标 @MainActor 是编译错误），而夹具属性是主线程隔离的：
    /// 所以用 async 版 setUp，建立夹具这一步回主线程做。
    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            root = FileManager.default.temporaryDirectory
                .appending(path: "curator-capture-routing-\(UUID().uuidString)")
            library = WikiLibrary(root: root)
            service = WikiCaptureService(library: library, fetcher: StubFetcher(), defaultSource: .sync)
        }
    }

    override func tearDown() async throws {
        await MainActor.run {
            try? FileManager.default.removeItem(at: root)
        }
        try await super.tearDown()
    }

    /// 库里建一个空的「微信文章」目录（空目录也算在——只看盘上有没有）
    private func makeWeixinDirectory() throws {
        try FileManager.default.createDirectory(
            at: root.appending(path: CaptureRouting.weixinArticleDirectory),
            withIntermediateDirectories: true
        )
    }

    // MARK: 判定

    func testOnlyWeixinArticleLinksAreRecognized() {
        XCTAssertTrue(CaptureRouting.isWeixinArticle(shortForm))
        XCTAssertTrue(CaptureRouting.isWeixinArticle(queryForm))
        XCTAssertTrue(CaptureRouting.isWeixinArticle("http://mp.weixin.qq.com/s/x"), "http 也算")
        XCTAssertTrue(CaptureRouting.isWeixinArticle("HTTPS://MP.WEIXIN.QQ.COM/s/x"), "域名不分大小写")

        // B 站分享链上的 share_source=WEIXIN：是 B 站视频，不是微信文章（2026-11-27 清待整理时的误命中教训）
        XCTAssertFalse(CaptureRouting.isWeixinArticle("https://b23.tv/abc123?share_source=WEIXIN"))
        XCTAssertFalse(CaptureRouting.isWeixinArticle("https://www.bilibili.com/video/BV1GJ411x7h7?share_source=WEIXIN"))
        XCTAssertFalse(CaptureRouting.isWeixinArticle("https://weixin.qq.com/"), "同是 weixin.qq.com 但不是 mp 子域")
        XCTAssertFalse(CaptureRouting.isWeixinArticle("https://example.com/r?u=https://mp.weixin.qq.com/s/x"), "域在查询串里不算")
        XCTAssertFalse(CaptureRouting.isWeixinArticle("mp.weixin.qq.com/s/x"), "没有协议头不成链接")
        XCTAssertFalse(CaptureRouting.isWeixinArticle(""))
        XCTAssertFalse(CaptureRouting.isWeixinArticle(nil))
    }

    // MARK: 落点优先级

    func testExplicitDirectoryWinsThenTheRuleThenInbox() {
        XCTAssertEqual(CaptureRouting.weixinArticleDirectory, "微信文章")
        XCTAssertEqual(
            CaptureRouting.destination(explicit: "AI/子目录", url: shortForm, weixinDirectoryExists: true),
            "AI/子目录",
            "显式指定的目录优先"
        )
        XCTAssertEqual(CaptureRouting.destination(explicit: nil, url: shortForm, weixinDirectoryExists: true), "微信文章")
        XCTAssertEqual(CaptureRouting.destination(explicit: nil, url: shortForm, weixinDirectoryExists: false), "_inbox", "目录不在了就照旧进待整理")
        XCTAssertEqual(CaptureRouting.destination(explicit: nil, url: "https://example.com/a", weixinDirectoryExists: true), "_inbox")
        XCTAssertEqual(CaptureRouting.destination(explicit: nil, url: nil, weixinDirectoryExists: true), "_inbox", "没有链接的条目（图片 / 技术栈）不路由")
    }

    // MARK: 经收录编排

    /// 公众号文章落「微信文章」，待整理一条不多；同一篇再收一次判重，不改位置
    func testWeixinArticleIsCapturedIntoTheDirectory() async throws {
        try makeWeixinDirectory()

        guard case let .created(article, degradedMetadata: _) = try await service.submit(
            CapturePayload(source: .url, value: queryForm)
        ) else { return XCTFail("首次收录应建条目") }

        XCTAssertTrue(article.path.hasPrefix("微信文章/"), "落在「微信文章」目录里")
        XCTAssertEqual(library.inboxCount, 0, "不进待整理")

        guard case let .existing(again) = try await service.submit(
            CapturePayload(source: .url, value: queryForm)
        ) else { return XCTFail("同一篇再收应判重") }
        XCTAssertEqual(again.path, article.path, "判重命中不改既有条目位置")
    }

    func testOtherLinksStillGoToInbox() async throws {
        try makeWeixinDirectory()

        guard case let .created(entry, degradedMetadata: _) = try await service.submit(
            CapturePayload(source: .url, value: "https://example.com/a")
        ) else { return XCTFail("应建条目") }

        XCTAssertTrue(entry.path.hasPrefix("_inbox/"))
        XCTAssertEqual(library.inboxCount, 1)
    }

    /// 目录被删掉 / 改名之后：公众号文章照旧进待整理，App 不替人把目录建回来
    func testWeixinArticleFallsBackToInboxWithoutTheDirectory() async throws {
        XCTAssertFalse(CaptureRouting.hasWeixinDirectory(under: root), "前提：库里还没有这个目录")

        guard case let .created(article, degradedMetadata: _) = try await service.submit(
            CapturePayload(source: .url, value: shortForm)
        ) else { return XCTFail("应建条目") }

        XCTAssertTrue(article.path.hasPrefix("_inbox/"))
        XCTAssertEqual(library.inboxCount, 1)
        XCTAssertFalse(CaptureRouting.hasWeixinDirectory(under: root), "不替人重建目录")
    }

    /// 手机分享面板选了目录、agent 的 create 给了 dest_dir：以它为准，公众号文章也一样
    func testExplicitDestinationWinsForWeixinArticles() async throws {
        try makeWeixinDirectory()
        XCTAssertTrue(CaptureRouting.hasWeixinDirectory(under: root), "空目录也算在")

        guard case let .created(article, degradedMetadata: _) = try await service.submit(
            CapturePayload(source: .url, value: shortForm, destDir: "AI")
        ) else { return XCTFail("应建条目") }

        XCTAssertTrue(article.path.hasPrefix("AI/"))
        XCTAssertEqual(library.inboxCount, 0)
    }

    // MARK: 侧栏入口（与来源目录同级的那一行，2026-12-02 用户：「和 github 同级」）

    /// 侧栏顶部「微信文章」那一行 = 库目录「微信文章」的过滤：只列那个目录里的条目，计数同口径；为空时有自己的空态
    func testWeixinScopeListsTheDirectory() async throws {
        try makeWeixinDirectory()
        guard case let .created(article, degradedMetadata: _) = try await service.submit(
            CapturePayload(source: .url, value: shortForm)
        ) else { return XCTFail("应建条目") }
        _ = try await service.submit(CapturePayload(source: .url, value: "https://example.com/a"))

        XCTAssertEqual(WikiQuery.Scope.weixin.title, "微信文章")
        XCTAssertEqual(WikiQuery.filtered(library.items, scope: .weixin, query: "").map(\.id), [article.id], "只列「微信文章」目录里的条目")
        XCTAssertEqual(library.weixinCount, 1)
        XCTAssertEqual(
            WikiQuery.filtered(library.items, scope: .directory(CaptureRouting.weixinArticleDirectory), query: "").map(\.id),
            [article.id],
            "与按目录过滤是同一批"
        )
        XCTAssertEqual(WikiEmptyKind.current(scope: .weixin, query: ""), .weixin, "空的时候说「微信文章里还没有文章」")
    }
}
