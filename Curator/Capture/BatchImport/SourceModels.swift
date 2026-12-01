import Foundation

// MARK: - 来源浏览的模型（目录 / 清单 / 条目）

//
// 2026-11-28 用户改主意（原话）：「我需要两个单独的目录, 在现在同步的位置, 一个 B 站一个 Dia, 然后顶部有切换 tab,
// B 站是各收藏夹名称和稍后再看. Dia 是各个收藏夹和正常打开. 把每个视频/网址都用 grid 表示……每个页可以点开详情,
// 右上角有选择收藏, 开启形态, 可以多选, 多选状态底部出现一个胶囊, 里面有"全选/收藏/取消"按钮」。
// 取代 2026-11-27/28 的同步清单（勾来源 → 整夹同步）：现在是逐条看、单条或多选着收。
// 收进来的仍进「待整理」、只收元数据、来源只留标签——这三条口径不变。

/// 侧栏里按来源分的两个目录
nonisolated enum SourceSection: String, Hashable, Sendable, CaseIterable {
    case bilibili
    case dia

    var title: String {
        switch self {
        case .bilibili: "B 站"
        case .dia: "Dia"
        }
    }
}

/// 目录下的一页清单（顶部 tab 条上的一项）。可保存：同步时随条目一起存成快照（SourceSnapshot）
nonisolated struct SourceShelf: Identifiable, Equatable, Hashable, Codable, Sendable {
    nonisolated enum Kind: Hashable, Codable, Sendable {
        case bilibiliFolder(id: Int64)
        case bilibiliWatchLater
        /// Dia 的顶层收藏夹（节点 id 已含 Chromium profile 目录名，跨文件不撞）
        case diaBookmarks(folderID: String)
        /// 书签栏里不在任何文件夹下的书签
        case diaLooseBookmarks
        /// Dia 此刻开着、但不在书签里的网址
        case diaOpenTabs
    }

    let kind: Kind
    /// 收藏夹名；其余清单的名字是固定的
    var title: String
    /// 条数；nil = 要拉过才知道
    var count: Int?

    init(kind: Kind, title: String? = nil, count: Int? = nil) {
        self.kind = kind
        self.title = title ?? Kind.fixedTitles[kind] ?? ""
        self.count = count
    }

    var id: String {
        kind.shelfID
    }

    /// 这个清单属于哪个目录
    var section: SourceSection {
        switch kind {
        case .bilibiliFolder, .bilibiliWatchLater: .bilibili
        case .diaBookmarks, .diaLooseBookmarks, .diaOpenTabs: .dia
        }
    }
}

extension SourceShelf.Kind {
    /// 清单 id 的真相源：来源 + 类别 + 夹 id；同一个夹不管从哪条路列出来，id 都一样
    nonisolated var shelfID: String {
        switch self {
        case let .bilibiliFolder(id): "bilibili:folder:\(id)"
        case .bilibiliWatchLater: "bilibili:watchlater"
        case let .diaBookmarks(folderID): "dia:bookmarks:\(folderID)"
        case .diaLooseBookmarks: "dia:bookmarks:loose"
        case .diaOpenTabs: "dia:tabs:open"
        }
    }

    /// 名字固定的清单；收藏夹的名字来自接口 / 书签文件
    nonisolated static let fixedTitles: [SourceShelf.Kind: String] = [
        .bilibiliWatchLater: "稍后再看",
        .diaLooseBookmarks: "书签栏",
        .diaOpenTabs: "打开的网址",
    ]
}

/// 清单里的一条：一个视频或一个网址。统一投影成「标题 + 链接 + 封面 + 来源标签」，收录走 ImportCandidate。
/// 可保存：同步时随清单存成快照，手机端经远程读面读到的也是这些字段。
nonisolated struct SourceItem: Identifiable, Equatable, Codable, Sendable {
    /// 清单内稳定键，带来源前缀（不同清单之间不撞）——选择集按它记
    let id: String
    let title: String
    let url: String
    let isVideo: Bool
    var summary: String?
    var cover: String?
    /// 视频：UP 主
    var author: String?
    /// 视频：秒
    var duration: Int?
    /// 落 frontmatter tags 的来源标签
    var sourceTag: String
    /// 收藏夹里的子文件夹路径 / 打开的网址所在的 Space
    var origin: String?

    var host: String? {
        URL(string: url)?.host
    }

    /// 与库里条目的时长角标同一格式（`WikiItem.durationLabel`）：0 / 负 / 缺省不出
    var durationLabel: String? {
        guard let duration, duration > 0 else { return nil }
        let seconds = duration % 60
        let minutes = (duration / 60) % 60
        let hours = duration / 3600
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var candidate: ImportCandidate {
        ImportCandidate(id: id, title: title, url: url, sourceTag: sourceTag, cover: cover)
    }

    init(bilibili video: BilibiliVideo, tag: String) {
        id = "bilibili:\(video.bvid)"
        title = video.title
        url = video.canonicalURL
        isVideo = true
        summary = video.summary
        cover = video.cover
        author = video.author
        duration = video.duration
        sourceTag = tag
        origin = nil
    }

    /// 收藏夹里的书签。所在路径的第一段是它所属的顶层收藏夹（清单名已经说了），其后的子文件夹记进 origin
    init(bookmark node: BookmarkNode) {
        id = "bookmark:\(node.id)"
        title = node.title
        url = node.url ?? ""
        isVideo = false
        sourceTag = node.sourceTag
        let innerFolders = node.path.dropFirst()
        origin = innerFolders.isEmpty ? nil : innerFolders.joined(separator: " / ")
    }

    init(tab: DiaTab) {
        id = "tab:\(tab.id)"
        title = tab.title
        url = tab.url
        isVideo = false
        sourceTag = ImportSourceTag.diaProfile(tab.profile)
        origin = tab.profile
    }
}
