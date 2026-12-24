import Foundation

// MARK: - 来源列表快照（「同步」保存下来的列表）

//
// 2026-11-29 用户：「我点同步, 是把列表同步成最新的, 不是进收藏, 同步和现在的刷新是同一个功能. 应该删除一个.
// 同步以后, 把最新列表落库, 不是进收藏, 这样我在手机上也能看, 我落库的意义在于我在手机上也能看, 有列表就够了!」
// 「收藏需要我自己一个一个点击! 不然我要选择干嘛啊!」
// 所以「同步」只做一件事：把来源当下的清单与条目（标题 / 链接 / 封面等）拉成最新的，存成一份快照；
// 它不产生任何库条目——收藏永远是用户自己在网格里一条条点。
// 快照落在资料库的 `_sources/`，跟着资料库一起同步到 GitHub，几台 Mac 共用一份（2026-12-24 用户：
// 「为什么 B 站, Dia, github 这些同步过的数据没有上传的 github?」——此前落在 App Support，不在同步范围里）。
// 它不是条目：扫描整个跳过这个文件夹，条目也不能挪进去（FileStore）。
// 进来源目录读的就是这份快照；点「同步」才联网重拉并覆盖。手机端经远程读面读同一份。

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

    var itemIDs: Set<String> {
        Set(shelves.flatMap { $0.items.map(\.id) })
    }
}

/// 存成的 json
nonisolated extension SourceSnapshot {
    /// 键排序、带缩进：便于人看，同步时也只有真正变了的行不同
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// 文件坏了、格式版本对不上 = nil
    static func decode(_ data: Data) -> SourceSnapshot? {
        guard
            let snapshot = try? JSONDecoder().decode(SourceSnapshot.self, from: data),
            snapshot.version == currentVersion
        else { return nil }
        return snapshot
    }

    /// 只读同步时间，不管格式版本：两台机器的列表撞上时比谁新
    static func syncedAt(in data: Data) -> Date? {
        struct Header: Decodable {
            let syncedAt: Date
        }
        return (try? JSONDecoder().decode(Header.self, from: data))?.syncedAt
    }
}

/// 快照的落盘处：资料库的 `_sources/<来源>.json`，一个来源一份。读写都经 WikiLibrary，换了资料库目录就跟着换
struct SourceSnapshotStore {
    let library: WikiLibrary

    static func fileName(for section: SourceSection) -> String {
        "\(section.rawValue).json"
    }

    /// 读这个来源保存的列表；没同步过、文件坏了、格式版本对不上 = nil
    func load(_ section: SourceSection) -> SourceSnapshot? {
        library.sourceList(named: Self.fileName(for: section)).flatMap(SourceSnapshot.decode)
    }

    /// 覆盖保存
    func save(_ snapshot: SourceSnapshot, for section: SourceSection) throws {
        try library.saveSourceList(snapshot.encoded(), named: Self.fileName(for: section))
    }

    // MARK: 旧位置

    /// 2026-12-24 之前列表存在这里（App Support/Curator/sources/），不进资料库
    static func legacyDirectory() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Curator", directoryHint: .isDirectory)
            .appending(path: "sources", directoryHint: .isDirectory)
    }

    /// 把旧位置的列表搬进资料库，每次启动调一次。资料库里那份更新就留资料库的；搬完删掉旧文件，下次启动就没事可做。
    /// 读不出来的旧文件不动；写资料库失败会抛出，旧文件也还在
    func adoptLegacyLists(from directory: URL? = legacyDirectory()) throws {
        guard let directory else { return }
        for section in SourceSection.allCases {
            let file = directory.appending(path: Self.fileName(for: section))
            guard let data = try? Data(contentsOf: file), let old = SourceSnapshot.decode(data) else { continue }
            if old.syncedAt > load(section)?.syncedAt ?? .distantPast {
                try save(old, for: section)
            }
            try FileManager.default.removeItem(at: file)
        }
    }
}
