@testable import Curator
import XCTest

// MARK: - 换范围后选中项跟上列表（2026-11-26 用户裁决）

/// 点了别的目录：原选中项还在新列表里就不动；不在就清空选中（不再出现「侧栏选 A、详情显示 B」）。
/// 任何情况下都不替用户选（2026-12-01 用户裁决「永远不自动选, 什么情况下都不应该自动选」）。搜索词变化不在此列。
@MainActor
final class WikiLibrarySelectionTests: XCTestCase {
    private var base: URL!
    private var library: WikiLibrary!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory
            .appending(path: "curator-selection-\(UUID().uuidString)", directoryHint: .isDirectory)
        let root = base.appending(path: "wiki", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        library = WikiLibrary(
            root: root,
            proposalStore: PendingProposalStore(fileURL: base.appending(path: "pending.jsonl"))
        )
        library.refresh()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
    }

    /// 建一条并移进指定目录，返回 id
    private func makeItem(_ id: String, title: String, directory: String) throws -> String {
        let created = try library.create(WikiItem(id: id, title: title, url: "https://example.com/\(id)", type: .product))
        _ = try library.move(id: created.id, toDirectory: directory)
        return created.id
    }

    func testSwitchingScopeNeverAutoSelects() throws {
        let itemA = try makeItem("00000001", title: "甲之条目", directory: "甲")
        _ = try makeItem("00000002", title: "乙之条目", directory: "乙")

        library.scope = .directory("甲")
        XCTAssertNil(library.selectedID, "进「甲」：原无选中，不替用户选第一条")

        library.selectedID = itemA
        library.scope = .directory("乙")

        XCTAssertNil(library.selectedID, "原选中项不在「乙」里：清空选中，详情出空选态，不选「乙」的第一条")
        XCTAssertFalse(library.filtered.isEmpty, "前提：「乙」不是空的")
    }

    func testSelectionStaysWhenStillInNewList() throws {
        let itemA = try makeItem("00000001", title: "甲之条目", directory: "甲")
        _ = try makeItem("00000002", title: "乙之条目", directory: "乙")

        library.scope = .directory("甲")
        library.selectedID = itemA
        library.scope = .all

        XCTAssertEqual(library.selectedID, itemA, "从「甲」切到「全部」：原选中项还在列表里，不动")
    }

    func testEmptyScopeClearsSelection() throws {
        _ = try makeItem("00000001", title: "甲之条目", directory: "甲")

        library.scope = .directory("甲")
        library.selectedID = library.filtered.first?.id
        XCTAssertNotNil(library.selectedID)

        library.scope = .directory("丙")

        XCTAssertNil(library.selectedID, "新范围一条都没有：清空选中，详情出空选态")
        XCTAssertTrue(library.filtered.isEmpty)
    }

    func testReselectingSameScopeKeepsSelection() throws {
        let itemA = try makeItem("00000001", title: "甲之条目", directory: "甲")
        library.scope = .directory("甲")
        library.selectedID = nil

        library.scope = .directory("甲")

        XCTAssertNil(library.selectedID, "点的是当前目录本身：不算换范围，不重新选")
        XCTAssertTrue(library.filtered.contains { $0.id == itemA })
    }

    func testQueryChangeDoesNotMoveSelection() throws {
        let itemZebra = try makeItem("00000001", title: "Zebra", directory: "甲")
        _ = try makeItem("00000002", title: "Walrus", directory: "乙")
        library.selectedID = itemZebra

        library.query = "Walrus"

        XCTAssertEqual(library.filtered.map(\.title), ["Walrus"], "前提：搜索结果里没有原选中项")
        XCTAssertEqual(library.selectedID, itemZebra, "搜索词变化不跟跳：每敲一个字换一条太闪")
    }

    func testLaunchDoesNotAutoSelect() throws {
        _ = try makeItem("00000001", title: "甲之条目", directory: "甲")
        _ = try makeItem("00000002", title: "乙之条目", directory: "乙")

        XCTAssertNil(library.selectedID, "启动时不自动选中（任何情况下都不替用户选）")
    }
}
