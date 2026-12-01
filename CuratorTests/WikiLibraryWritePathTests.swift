@testable import Curator
import XCTest

// MARK: - 应用内写入路径：写后就地更新内存，不靠重扫磁盘

/// 资料库只经应用修改（界面 / MCP / 扩展收录同一个 WikiLibrary），所以每个写方法必须
/// 自己把内存投影改对——不再有轮询兜底。这里锁死 move 与 proposeMove 的即时可见性。
@MainActor
final class WikiLibraryWritePathTests: XCTestCase {
    private var root: URL!
    private var library: WikiLibrary!

    override func setUpWithError() throws {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "curator-write-path-\(UUID().uuidString)", directoryHint: .isDirectory)
        root = base.appending(path: "wiki", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        library = WikiLibrary(
            root: root,
            proposalStore: PendingProposalStore(fileURL: base.appending(path: "pending.jsonl"))
        )
        library.refresh()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
    }

    private func makeItem() throws -> WikiItem {
        try library.create(WikiItem(id: "a1b2c3d4", title: "归位样例", url: "https://example.com/a", type: .product))
    }

    func testMoveUpdatesItemInPlaceWithoutRescan() throws {
        let created = try makeItem()
        XCTAssertTrue(created.path.hasPrefix("_inbox/"))

        let moved = try library.move(id: created.id, toDirectory: "开发/工具")

        XCTAssertEqual(library.items.count, 1, "就地替换，不增不减")
        XCTAssertEqual(library.item(id: created.id)?.path, moved.path)
        XCTAssertTrue(moved.path.hasPrefix("开发/工具/"))
        XCTAssertEqual(library.inboxCount, 0, "离开待整理即刻反映到计数")
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appending(path: moved.path).path))
    }

    func testProposeMoveIsVisibleImmediately() throws {
        let created = try makeItem()
        XCTAssertTrue(library.pendingProposals.isEmpty)

        try library.proposeMove(id: created.id, destDir: "开发", reason: "是开发工具")

        XCTAssertEqual(library.pendingProposals.map(\.id), [created.id], "不等下次读盘，侧栏「待确认」即刻出现")
        XCTAssertEqual(library.pendingProposals.first?.destDir, "开发")
    }

    /// 改目录：放进你选的目录（不是建议的那个），建议随之移出待确认
    func testAdoptProposalToAnotherDirectory() throws {
        let created = try makeItem()
        try library.proposeMove(id: created.id, destDir: "开发", reason: "是开发工具")
        let proposal = try XCTUnwrap(library.pendingProposals.first)

        let moved = try library.adoptProposal(proposal, toDirectory: "应用/效率")

        XCTAssertTrue(moved.path.hasPrefix("应用/效率/"), "放进选的目录，不是建议的「开发」")
        XCTAssertTrue(library.pendingProposals.isEmpty, "改目录后这条建议移出待确认")
        XCTAssertEqual(library.inboxCount, 0)
    }

    /// 改目录失败（条目已不在）：抛错、建议留着，不静默吞掉
    func testAdoptProposalToAnotherDirectoryKeepsProposalOnFailure() throws {
        let created = try makeItem()
        try library.proposeMove(id: created.id, destDir: "开发", reason: "是开发工具")
        let proposal = try XCTUnwrap(library.pendingProposals.first)
        try library.delete(id: created.id)

        XCTAssertThrowsError(try library.adoptProposal(proposal, toDirectory: "应用"))
        XCTAssertEqual(library.pendingProposals.map(\.id), [created.id], "没做成就不移出")
    }
}
