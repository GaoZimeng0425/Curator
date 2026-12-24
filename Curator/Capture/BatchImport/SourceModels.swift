import Foundation

// MARK: - 来源浏览的模型（目录 / 清单 / 条目）

//
// 2026-11-28 用户改主意（原话）：「我需要两个单独的目录, 在现在同步的位置, 一个 B 站一个 Dia, 然后顶部有切换 tab,
// B 站是各收藏夹名称和稍后再看. Dia 是各个收藏夹和正常打开. 把每个视频/网址都用 grid 表示……每个页可以点开详情,
// 右上角有选择收藏, 开启形态, 可以多选, 多选状态底部出现一个胶囊, 里面有"全选/收藏/取消"按钮」。
// 取代 2026-11-27/28 的同步清单（勾来源 → 整夹同步）：现在是逐条看、单条或多选着收。
// 收进来的仍进「待整理」、只收元数据、来源只留标签——这三条口径不变。
// 2026-12-02 用户：「加一个需求, github 星标, 我 github 上有很多我 star 的项目, 也要列出来」——
// 加第三个来源目录 GitHub：清单是「星标」一页（最近星标的在前），口径与 B 站 / Dia 相同（同步只存列表）。

/// 侧栏里按来源分的目录：B 站、Dia、GitHub（次序即侧栏次序）
nonisolated enum SourceSection: String, Hashable, Sendable, CaseIterable {
    case bilibili
    case dia
    case github

    var title: String {
        switch self {
        case .bilibili: "B 站"
        case .dia: "Dia"
        case .github: "GitHub"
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
        /// GitHub 上星标过的全部仓库
        case githubStars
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
        case .githubStars: .github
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
        case .githubStars: "github:stars"
        }
    }

    /// 名字固定的清单；收藏夹的名字来自接口 / 书签文件
    nonisolated static let fixedTitles: [SourceShelf.Kind: String] = [
        .bilibiliWatchLater: "稍后再看",
        .diaLooseBookmarks: "书签栏",
        .diaOpenTabs: "打开的网址",
        .githubStars: "星标",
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
    /// 视频：UP 主；GitHub 仓库：所属账号（卡片脚行，没有就用域名）
    var author: String?
    /// 视频：秒
    var duration: Int?
    /// 落 frontmatter tags 的来源标签
    var sourceTag: String
    /// 来源侧的归属说明，卡片的第三行：收藏夹里的子文件夹路径 / 打开的网址所在的 Space /
    /// GitHub 仓库的星数与主语言（「★ 365 · Swift」）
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

    /// 星标的一个仓库：标题 = 账号/仓库名（光「core」「utils」这种仓库名不唯一），封面 = 仓库预览图，
    /// 脚行 = 所属账号，第三行 = 星数与主语言。id 用小写全名——同一个仓库不管哪条路列出来都一样
    init(starred repo: GitHubStarredRepo) {
        id = "github:\(repo.nameWithOwner.lowercased())"
        title = repo.nameWithOwner
        url = repo.url
        isVideo = false
        summary = repo.description
        cover = repo.openGraphImageUrl
        author = repo.owner.login
        sourceTag = ImportSourceTag.githubStars
        origin = Self.starsLine(count: repo.stargazerCount, language: repo.primaryLanguage?.name)
    }

    /// 「★ 365 · Swift」；没有主语言（纯文档仓库等）就只有星数
    nonisolated static func starsLine(count: Int, language: String?) -> String {
        var line = "★ \(count.formatted())"
        if let language, !language.isEmpty {
            line += " · \(language)"
        }
        return line
    }
}

// MARK: - 来源目录里的搜索（只筛网格里显示的条目，不动保存的列表）

//
// 2026-12-02 用户：「加个快捷键, cmd+f 聚焦搜索框」。库里的搜索框早就有 ⌘F（菜单「编辑 › 搜索」），
// 三个来源目录却没有搜索框——按了没反应。补一个筛当前清单的搜索：与库里的搜索同口径（按空白拆词、多词 AND、不分大小写），
// 查标题 / 简介 / 作者 / 链接 / 归属说明（GitHub 仓库的第三行带主语言，搜「Swift」能搜到）。

nonisolated enum SourceSearch {
    static func matches(_ item: SourceItem, terms: [String]) -> Bool {
        terms.allSatisfy { term in
            item.title.localizedCaseInsensitiveContains(term)
                || (item.summary?.localizedCaseInsensitiveContains(term) ?? false)
                || (item.author?.localizedCaseInsensitiveContains(term) ?? false)
                || item.url.localizedCaseInsensitiveContains(term)
                || (item.origin?.localizedCaseInsensitiveContains(term) ?? false)
        }
    }

    static func filter(_ items: [SourceItem], query: String) -> [SourceItem] {
        let terms = WikiQuery.terms(of: query)
        guard !terms.isEmpty else { return items }
        return items.filter { matches($0, terms: terms) }
    }
}
