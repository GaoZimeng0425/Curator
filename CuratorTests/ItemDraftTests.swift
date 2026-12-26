@testable import Curator
import XCTest

// MARK: - 详情页草稿只写用户改过的字段

//
// 2026-12-25 实况：打开一条刚收的文章、后台把正文补上、再切走，正文 19497 字变 0、标题退回域名——
// 详情页把打开时读进来的旧草稿整份写回去了。

@MainActor
final class ItemDraftTests: XCTestCase {
    private var root: URL!
    private var library: WikiLibrary!

    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            root = FileManager.default.temporaryDirectory
                .appending(path: "curator-draft-\(UUID().uuidString)", directoryHint: .isDirectory)
            library = WikiLibrary(root: root)
        }
    }

    override func tearDown() async throws {
        await MainActor.run { _ = try? FileManager.default.removeItem(at: root) }
        try await super.tearDown()
    }

    /// 只是看了一眼就走：等的时候补上的正文和标题都要在，也不该写盘。
    func testLeavingWithoutEditingWritesNothing() throws {
        let item = try makeItem()
        let opened = ItemDraft(item)
        _ = try library.patch(id: item.id, title: "抓到的标题", body: "后台补上的正文")
        var writes = 0
        library.onWrite = { writes += 1 }

        try library.save(opened, since: opened, id: item.id)

        XCTAssertEqual(library.item(id: item.id)?.body, "后台补上的正文")
        XCTAssertEqual(library.item(id: item.id)?.title, "抓到的标题")
        XCTAssertEqual(writes, 0)
    }

    /// 只改了笔记：存笔记，等的时候补上的正文不动。
    func testSavingOneFieldLeavesTheOthersAsTheyAreNow() throws {
        let item = try makeItem()
        let opened = ItemDraft(item)
        _ = try library.patch(id: item.id, body: "后台补上的正文")
        var draft = opened
        draft.note = "我的笔记"

        try library.save(draft, since: opened, id: item.id)

        XCTAssertEqual(library.item(id: item.id)?.note, "我的笔记")
        XCTAssertEqual(library.item(id: item.id)?.body, "后台补上的正文")
    }

    /// 改过的字段照存，包括清空。
    func testEditedFieldsAreSaved() throws {
        let item = try makeItem()
        let opened = ItemDraft(item)
        var draft = opened
        draft.title = "新标题"
        draft.description = ""
        draft.tags = "swift，终端, "
        draft.body = "手写的正文"

        try library.save(draft, since: opened, id: item.id)

        let saved = try XCTUnwrap(library.item(id: item.id))
        XCTAssertEqual(saved.title, "新标题")
        XCTAssertNil(saved.description)
        XCTAssertEqual(saved.tags, ["swift", "终端"])
        XCTAssertEqual(saved.body, "手写的正文")
    }

    private func makeItem() throws -> WikiItem {
        var draft = WikiItem(id: WikiID.derive(from: "https://example.com/a"), title: "example.com", url: "https://example.com/a", type: .article)
        draft.description = "描述"
        return try library.create(draft)
    }
}
