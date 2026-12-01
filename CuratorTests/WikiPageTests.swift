@testable import Curator
import XCTest

// MARK: - Wiki 页（2026-12-01）：编解码、条目引用、渲染、存储与资料库写路径

final class WikiPageCodecTests: XCTestCase {
    func testRoundTripKeepsTitleWithColonAndQuotes() throws {
        let page = WikiPage(
            slug: "agent-记忆库",
            title: "Agent 记忆库: \"六条路线\"",
            summary: "agent 怎么跨会话记住东西",
            updated: Date(timeIntervalSince1970: 1_764_570_000),
            body: "## 路线\n\n- [[a1b2c3d4]] memorix"
        )

        let decoded = try WikiPageCodec.decode(WikiPageCodec.encode(page), slug: page.slug)

        XCTAssertEqual(decoded, page, "标题里的冒号、引号不会把头部写坏")
    }

    func testDecodeRejectsTextWithoutFrontmatter() {
        XCTAssertThrowsError(try WikiPageCodec.decode("# 只有正文", slug: "x"))
        XCTAssertThrowsError(try WikiPageCodec.decode("---\nsummary: \"无标题\"\n---\n正文", slug: "x")) { error in
            XCTAssertEqual(error as? WikiPageError, .missingTitle)
        }
    }

    func testItemRefsAreDedupedInOrderAndIgnoreMalformedIds() {
        let body = "[[a1b2c3d4]] 与 [[00000001|带显示名]]，再提 [[a1b2c3d4|mem0]]；[[ABCDEF12]] 与 [[123]] 不算"
        XCTAssertEqual(WikiPageCodec.itemRefs(in: body), ["a1b2c3d4", "00000001"])
    }

    /// 显示名（[[id|mem0]]）优先；没写就用标题，GitHub 的长标题缩成 owner/repo（2026-12-01：表格一格塞满长标题）
    func testRenderUsesAliasThenShortTitle() {
        let titles = ["e273e10f": "GitHub - mem0ai/mem0: The Memory Layer for AI Agents - Drop-in memory"]

        XCTAssertEqual(
            WikiPageRender.markdown("[[e273e10f|mem0]]、[[e273e10f]]、[[deadbeef|旧项目]]") { titles[$0] },
            "[mem0](curator-item://e273e10f)、[mem0ai/mem0](curator-item://e273e10f)、~~旧项目~~（已不在库）"
        )
        XCTAssertEqual(WikiPageRender.shortTitle("Koed"), "Koed", "不是 GitHub 标题原样")
    }

    func testSlugDerivationAndValidation() {
        XCTAssertEqual(WikiPageCodec.slug(for: "Agent 记忆库"), "agent-记忆库")
        XCTAssertEqual(WikiPageCodec.slug(for: "!!!"), "page", "标题里没有可用字符时给个兜底名")
        XCTAssertEqual(WikiPageCodec.slug(for: "Log"), "log-page", "避开日志文件名")
        XCTAssertTrue(WikiPageCodec.isValidSlug("agent-记忆库"))
        XCTAssertFalse(WikiPageCodec.isValidSlug("../etc"), "不能逃出 _wiki/")
        XCTAssertFalse(WikiPageCodec.isValidSlug("a/b"))
        XCTAssertFalse(WikiPageCodec.isValidSlug("log"))
        XCTAssertFalse(WikiPageCodec.isValidSlug("_hidden"))
        XCTAssertFalse(WikiPageCodec.isValidSlug("Upper"))
        XCTAssertFalse(WikiPageCodec.isValidSlug(""))
    }

    func testRenderTurnsRefsIntoItemLinksAndMarksMissingOnes() {
        let titles = ["a1b2c3d4": "[EMNLP 2025] MemoryOS"]

        let rendered = WikiPageRender.markdown("见 [[a1b2c3d4]] 与 [[deadbeef]]") { titles[$0] }

        XCTAssertEqual(
            rendered,
            "见 [\\[EMNLP 2025\\] MemoryOS](curator-item://a1b2c3d4) 与 ~~deadbeef~~（已不在库）",
            "标题里的方括号转义，链接不断；库里没有的标出来"
        )
    }

    func testItemLinkClicksAreHandedToTheApp() throws {
        let url = try XCTUnwrap(URL(string: "curator-item://a1b2c3d4"))
        XCTAssertEqual(
            MarkdownHTML.navigationDecision(url: url, isLinkActivation: true, isPendingDocumentLoad: false, documentURL: nil, base: nil),
            .openExternally(url)
        )
    }
}

@MainActor
final class WikiLibraryPageTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var library: WikiLibrary!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory
            .appending(path: "curator-pages-\(UUID().uuidString)", directoryHint: .isDirectory)
        root = base.appending(path: "wiki", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        library = WikiLibrary(root: root, proposalStore: PendingProposalStore(fileURL: base.appending(path: "pending.jsonl")))
        library.refresh()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
    }

    private func makeItem(_ id: String = "a1b2c3d4") throws -> WikiItem {
        try library.create(WikiItem(id: id, title: "memorix", url: "https://example.com/\(id)", type: .product))
    }

    func testWriteCreatesThenUpdatesAndLogsEachTime() throws {
        let created = try library.writePage(slug: nil, title: "Agent 记忆库", summary: "六条路线", body: "[[a1b2c3d4]]")
        XCTAssertTrue(created.created)
        XCTAssertEqual(created.page.slug, "agent-记忆库")
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appending(path: "_wiki/agent-记忆库.md").path))

        let updated = try library.writePage(slug: "agent-记忆库", title: "Agent 记忆库", summary: "七条路线", body: "更新")
        XCTAssertFalse(updated.created, "同名即覆盖")
        XCTAssertEqual(library.pages.map(\.summary), ["七条路线"], "就地更新内存，不重扫")

        let log = try XCTUnwrap(library.wikiLog)
        XCTAssertTrue(log.contains("新建 · 「Agent 记忆库」"))
        XCTAssertTrue(log.contains("更新 · 「Agent 记忆库」"))
    }

    func testPagesAreReadBackAndNotScannedAsItems() throws {
        _ = try makeItem()
        try library.writePage(slug: nil, title: "Agent 记忆库", summary: "", body: "[[a1b2c3d4]]")

        let fresh = WikiLibrary(root: root, proposalStore: PendingProposalStore(fileURL: base.appending(path: "p2.jsonl")))
        fresh.refresh()

        XCTAssertEqual(fresh.pages.map(\.title), ["Agent 记忆库"], "重新读盘读得回来")
        XCTAssertEqual(fresh.items.map(\.id), ["a1b2c3d4"], "_wiki/ 里的页与 log.md 不算条目")
        XCTAssertTrue(fresh.failures.isEmpty, "也不算解析失败")
    }

    func testBacklinksFollowReferences() throws {
        let item = try makeItem()
        try library.writePage(slug: "memory", title: "记忆", summary: "", body: "[[\(item.id)]]")
        try library.writePage(slug: "other", title: "别的", summary: "", body: "无引用")

        XCTAssertEqual(library.pagesReferencing(itemID: item.id).map(\.slug), ["memory"])
    }

    /// 删除走系统废纸篓（真实用户数据，测试不触发）：只测打开一页与删一页不存在的页
    func testOpenPageAndDeleteMissingPage() throws {
        try library.writePage(slug: "memory", title: "记忆", summary: "", body: "x")
        library.openPage(slug: "memory")
        XCTAssertEqual(library.scope, .wiki)
        XCTAssertEqual(library.selectedPageSlug, "memory")

        XCTAssertThrowsError(try library.deletePage(slug: "nope")) { error in
            XCTAssertEqual(error as? WikiPageError, .notFound("nope"))
        }
        XCTAssertEqual(library.pages.map(\.slug), ["memory"], "删不存在的页不动别的页")
    }

    func testWriteRejectsBadInput() {
        XCTAssertThrowsError(try library.writePage(slug: nil, title: "  ", summary: "", body: "x")) { error in
            XCTAssertEqual(error as? WikiPageError, .missingTitle)
        }
        XCTAssertThrowsError(try library.writePage(slug: "../x", title: "t", summary: "", body: "x")) { error in
            XCTAssertEqual(error as? WikiPageError, .invalidSlug("../x"))
        }
    }

    func testItemsCannotBeMovedIntoWikiFolder() throws {
        let item = try makeItem()
        XCTAssertThrowsError(try library.move(id: item.id, toDirectory: "_wiki"), "挪进去等于从库里消失")
        XCTAssertThrowsError(try library.move(id: item.id, toDirectory: "_wiki/sub"))
    }

    func testRevealItemLeavesWikiAndSelectsTheItem() throws {
        let item = try makeItem()
        library.scope = .wiki
        library.query = "挡住它的搜索词"

        library.revealItem(id: item.id)

        XCTAssertEqual(library.scope, .all)
        XCTAssertEqual(library.query, "")
        XCTAssertEqual(library.selectedID, item.id)
    }
}
