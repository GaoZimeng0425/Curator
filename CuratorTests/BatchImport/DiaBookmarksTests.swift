@testable import Curator
import XCTest

// MARK: - Dia 收藏夹（Chromium 书签文件）解析（批量收录来源）

@MainActor
final class DiaBookmarksTests: XCTestCase {
    /// 两层文件夹 + 顶层直属书签 + 空的「其他书签」+ 有一条的「移动设备书签」
    private func fixture() throws -> Data {
        Data(
            """
            {
              "roots": {
                "bookmark_bar": {
                  "name": "Bookmarks Bar", "type": "folder", "id": "1",
                  "children": [
                    { "type": "folder", "id": "10", "name": "Develop", "children": [
                      { "type": "url", "id": "11", "name": "Git Explorer", "url": "https://gitexplorer.com/" },
                      { "type": "folder", "id": "12", "name": "Quick Reference", "children": [
                        { "type": "url", "id": "13", "name": "Cheatsheet", "url": "https://example.com/cheat" }
                      ]}
                    ]},
                    { "type": "url", "id": "20", "name": "Loose", "url": "https://example.com/loose" }
                  ]
                },
                "other": { "name": "Other Bookmarks", "type": "folder", "id": "2", "children": [] },
                "synced": { "name": "Mobile Bookmarks", "type": "folder", "id": "3", "children": [
                  { "type": "url", "id": "30", "name": "Mobile one", "url": "https://example.com/m" }
                ]}
              },
              "version": 1
            }
            """.utf8
        )
    }

    func testParseBuildsTopLevelNodesInOrder() throws {
        let roots = try DiaBookmarks.parse(json: fixture(), profileKey: "Profile 1")

        XCTAssertEqual(roots.map(\.title), ["Develop", "Loose", "移动设备书签"], "空的根不成节点")
        XCTAssertEqual(roots.map(\.depth), [0, 0, 0])
        XCTAssertTrue(roots[0].isFolder)
        XCTAssertEqual(roots[1].url, "https://example.com/loose", "顶层直属书签是书签不是文件夹")
        XCTAssertFalse(roots[1].isFolder)
    }

    func testSourceTagFollowsFolderPath() throws {
        let roots = try DiaBookmarks.parse(json: fixture(), profileKey: "Profile 1")

        let develop = roots[0]
        XCTAssertEqual(develop.allBookmarks.map(\.title), ["Git Explorer", "Cheatsheet"], "子树内全部书签，深度优先")
        XCTAssertEqual(develop.allBookmarks.map(\.sourceTag), ["书签/Develop", "书签/Develop/Quick Reference"], "标签按各自的真实文件夹路径")
        XCTAssertEqual(develop.allFolders.map(\.title), ["Develop", "Quick Reference"], "文件夹本身也是可勾选的来源")
        XCTAssertEqual(roots[1].sourceTag, "书签", "顶层直属书签没有文件夹路径")
        XCTAssertEqual(roots[2].allBookmarks.map(\.sourceTag), ["书签/移动设备书签"], "独立根套一层同名文件夹")
    }

    func testNodeIDsArePrefixedWithProfileKey() throws {
        let bookmarks = try DiaBookmarks.parse(json: fixture(), profileKey: "Profile 1").flatMap(\.allBookmarks)

        XCTAssertEqual(bookmarks.map(\.id), ["Profile 1#11", "Profile 1#13", "Profile 1#20", "Profile 1#30"], "节点 id 只在单份文件内唯一，冠上 profile 目录名防撞")
        XCTAssertEqual(bookmarks.first?.candidate?.url, "https://gitexplorer.com/")
    }

    func testEmptyFolderIsNotASource() throws {
        let json = Data(#"""
        {"roots": {"bookmark_bar": {"children": [
          {"type": "folder", "id": "10", "name": "空文件夹", "children": [
            {"type": "folder", "id": "11", "name": "还是空的", "children": []}
          ]},
          {"type": "url", "id": "20", "name": "有内容", "url": "https://example.com/a"}
        ]}}}
        """#.utf8)

        let roots = try DiaBookmarks.parse(json: json, profileKey: "Profile 1")

        XCTAssertEqual(roots.flatMap(\.allFolders).count, 0, "没有可收内容的文件夹不成来源")
        XCTAssertEqual(roots.flatMap(\.allBookmarks).map(\.title), ["有内容"])
    }

    func testMalformedJSONThrows() {
        for json in [Data("{}".utf8), Data("not json".utf8), Data(#"{"roots": []}"#.utf8)] {
            XCTAssertThrowsError(try DiaBookmarks.parse(json: json, profileKey: "Profile 1")) { error in
                XCTAssertEqual(error as? DiaBookmarkError, .malformed)
            }
        }
    }

    func testLoadReadsEveryProfileAndReportsUnreadableOnes() throws {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "curator-dia-bookmarks-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: base.appending(path: "Profile 1"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: base.appending(path: "Profile 2"), withIntermediateDirectories: true)
        try fixture().write(to: base.appending(path: "Profile 1/Bookmarks"))
        try Data("{ 坏掉的".utf8).write(to: base.appending(path: "Profile 2/Bookmarks"))
        try Data(#"{"profile":{}}"#.utf8).write(to: base.appending(path: "Local State"))
        defer { try? FileManager.default.removeItem(at: base) }

        let loaded = DiaBookmarks.load(from: base)

        XCTAssertEqual(loaded.unreadable, ["Profile 2"], "坏掉的那份如实报出")
        XCTAssertEqual(loaded.roots.map(\.title), ["Develop", "Loose", "移动设备书签"], "其余照常，不受影响")
    }
}
