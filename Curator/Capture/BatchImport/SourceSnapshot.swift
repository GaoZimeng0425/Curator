import Foundation

// MARK: - 来源列表快照（「同步」保存下来的列表）

//
// 2026-11-29 用户：「我点同步, 是把列表同步成最新的, 不是进收藏, 同步和现在的刷新是同一个功能. 应该删除一个.
// 同步以后, 把最新列表落库, 不是进收藏, 这样我在手机上也能看, 我落库的意义在于我在手机上也能看, 有列表就够了!」
// 「收藏需要我自己一个一个点击! 不然我要选择干嘛啊!」
// 所以「同步」只做一件事：把来源当下的清单与条目（标题 / 链接 / 封面等）拉成最新的，存成一份快照；
// 它不产生任何库条目——收藏永远是用户自己在网格里一条条点。
// 快照落在 App Support 下（不是资料库目录）：资料库里只有条目，这份列表不是条目，也不该被扫成条目。
// 进来源目录读的就是这份快照；点「同步」才联网重拉并覆盖。手机端经远程读面读同一份。
// 2026-12-07 起库根会多一个 _sources/：GitHub 同步推的是快照的副本，只为推送而放（SourceSnapshotMirror）；
// App 读的仍然是 App Support 这一份，库扫描也碰不到它（只认 .md）。

/// 一个来源（B 站 / Dia）某次同步保存下来的列表：几页清单，每页带自己的条目
nonisolated struct SourceSnapshot: Codable, Equatable, Sendable {
    /// 快照格式的版本；格式变了就 +1，旧版读不出来当没有
    static let currentVersion = 1

    var version: Int
    var syncedAt: Date
    var shelves: [Shelf]
    /// 同步时有几份 Dia 书签文件读不出来（页面说明行用）；B 站恒空
    var unreadableBookmarkFiles: [String]

    nonisolated struct Shelf: Codable, Equatable, Sendable {
        var shelf: SourceShelf
        var items: [SourceItem]
    }

    init(syncedAt: Date = .now, shelves: [Shelf], unreadableBookmarkFiles: [String] = []) {
        version = Self.currentVersion
        self.syncedAt = syncedAt
        self.shelves = shelves
        self.unreadableBookmarkFiles = unreadableBookmarkFiles
    }

    /// 某一页清单的条目；没有这一页 = 空
    func items(inShelf id: String) -> [SourceItem] {
        shelves.first { $0.shelf.id == id }?.items ?? []
    }

    /// 这个来源一共多少条
    var itemCount: Int {
        shelves.reduce(0) { $0 + $1.items.count }
    }
}

/// 快照的落盘处：App Support/Curator/sources/<来源>.json，一个来源一份
final nonisolated class SourceSnapshotStore: Sendable {
    static let directoryName = "sources"

    let directory: URL

    /// directory 传 nil = 生产容器解析失败路径：读写都静默不达——测试一律注入临时目录
    init(directory: URL? = SourceSnapshotStore.defaultDirectory()) {
        self.directory = directory ?? URL(fileURLWithPath: "/no-source-snapshot-store")
    }

    static func defaultDirectory() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Curator", directoryHint: .isDirectory)
            .appending(path: directoryName, directoryHint: .isDirectory)
    }

    func fileURL(for section: SourceSection) -> URL {
        directory.appending(path: "\(section.rawValue).json")
    }

    /// 读这个来源保存的列表；没同步过、文件坏了、格式版本对不上 = nil
    func load(_ section: SourceSection) -> SourceSnapshot? {
        guard
            let data = try? Data(contentsOf: fileURL(for: section)),
            let snapshot = try? JSONDecoder().decode(SourceSnapshot.self, from: data),
            snapshot.version == SourceSnapshot.currentVersion
        else { return nil }
        return snapshot
    }

    /// 覆盖保存（原子写；键排序、带缩进，便于人看）
    func save(_ snapshot: SourceSnapshot, for section: SourceSection) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(snapshot).write(to: fileURL(for: section), options: .atomic)
    }
}
