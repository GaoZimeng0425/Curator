@testable import Curator
import XCTest

// MARK: - 来源快照的镜像副本（App Support/sources/*.json → 库根 _sources/）

//
// 2026-12-07 用户：「可以, 来源快照我也想保存」。副本原样复制；内容没变不重写（来源每同步一次都重写整份快照，
// 内容没变不该算改动）；正本里没了的，副本跟着删。全程临时目录。

final class SourceSnapshotMirrorTests: XCTestCase {
    private var scratch: URL!
    private var sources: URL!
    private var root: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appending(path: "snapshot-mirror-\(UUID().uuidString)", directoryHint: .isDirectory)
        sources = scratch.appending(path: "sources", directoryHint: .isDirectory)
        root = scratch.appending(path: "library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: scratch)
    }

    func testSnapshotsAreCopiedVerbatimNextToTheLibrary() throws {
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        try write(#"{"version":1,"shelves":[]}"#, named: "bilibili.json")

        let changed = try SourceSnapshotMirror.sync(from: sources, to: root)

        let copy = root.appending(path: "_sources/bilibili.json")
        XCTAssertTrue(changed)
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), #"{"version":1,"shelves":[]}"#)
    }

    func testUnchangedSnapshotsAreLeftAlone() async throws {
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        try write(#"{"version":1}"#, named: "dia.json")
        _ = try SourceSnapshotMirror.sync(from: sources, to: root)
        let copy = root.appending(path: "_sources/dia.json")
        let written = try copy.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        // 隔开一秒多：修改时间再一样就不是因为写得快
        try await Task.sleep(for: .milliseconds(1100))

        let changed = try SourceSnapshotMirror.sync(from: sources, to: root)

        let again = try copy.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        XCTAssertFalse(changed)
        XCTAssertEqual(written, again, "内容没变：文件不动")
    }

    func testChangedSnapshotsAreRewrittenAndOnesTheSourceNoLongerHasAreRemoved() throws {
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        try write("旧的一版", named: "bilibili.json")
        try write("还在", named: "dia.json")
        _ = try SourceSnapshotMirror.sync(from: sources, to: root)
        try write("新的一版", named: "bilibili.json")
        try FileManager.default.removeItem(at: sources.appending(path: "dia.json"))

        let changed = try SourceSnapshotMirror.sync(from: sources, to: root)

        let bilibili = try String(contentsOf: root.appending(path: "_sources/bilibili.json"), encoding: .utf8)
        XCTAssertTrue(changed)
        XCTAssertEqual(bilibili, "新的一版")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appending(path: "_sources/dia.json").path))
    }

    func testNothingHappensWhileThereAreNoSnapshots() throws {
        let noDirectory = try SourceSnapshotMirror.sync(from: nil, to: root)
        let empty = try SourceSnapshotMirror.sync(from: sources, to: root)

        XCTAssertFalse(noDirectory)
        XCTAssertFalse(empty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appending(path: SourceSnapshotMirror.directoryName).path),
                       "库里不该凭空多出一个空文件夹")
    }

    func testOnlyJSONIsMirrored() throws {
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        try write("{}", named: "github.json")
        try write("不是快照", named: "notes.txt")

        _ = try SourceSnapshotMirror.sync(from: sources, to: root)

        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appending(path: "_sources/github.json").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appending(path: "_sources/notes.txt").path))
    }

    // MARK: 内部

    private func write(_ text: String, named name: String) throws {
        try Data(text.utf8).write(to: sources.appending(path: name))
    }
}
