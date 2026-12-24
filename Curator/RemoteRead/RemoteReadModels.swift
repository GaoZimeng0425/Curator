import Foundation

// MARK: - 只读面 DTO 与分页纯函数（FR1.2/FR1.3/NFR2）

/// JSON 形状的唯一事实源：字段名 camelCase，Android 端 kotlinx-serialization
/// 同名对齐（dto.kt 直译本结构）。created 一律 Unix 秒 Int64——端侧不猜时区/格式。
nonisolated enum RemoteReadModels {
    // MARK: 树（tree 端点）

    struct TreeNode: Codable, Equatable, Sendable {
        var name: String
        /// 相对资料库根的目录路径（WikiTree 同口径；_inbox 不入树）
        var path: String
        var count: Int
        var children: [TreeNode]
    }

    struct TreeResponse: Codable, Equatable, Sendable {
        var nodes: [TreeNode]
    }

    // MARK: 列表（items 端点）

    struct ItemSummary: Codable, Equatable, Sendable {
        var id: String
        var title: String
        var url: String?
        var site: String?
        var type: String
        var tags: [String]
        var starred: Bool
        var created: Int64
        var description: String?
        /// 远程封面 URL（http(s)）：直接随 JSON 下发由端侧加载——Mac 不新增出网点（NFR4）
        var cover: String?
        /// 库内有本地图（images/<id>.<ext>）→ true：端侧经 images 端点取字节（FR4.1）
        var hasImage: Bool
        var status: String?
        var author: String?
        /// 视频时长（秒）；缺省 nil——不猜格式（WikiItem duration 契约）
        var duration: Int?
        /// 所在目录（相对资料库根；"_inbox" = 待整理，"" = 根目录）——手机列表行与 Mac 一样标出目录（2026-12-01）
        var dir: String?
    }

    struct PageMeta: Codable, Equatable, Sendable {
        var page: Int
        var pageSize: Int
        var total: Int
        var totalPages: Int
    }

    struct ItemsResponse: Codable, Equatable, Sendable {
        var items: [ItemSummary]
        var page: PageMeta
    }

    // MARK: 详情（items/{id}：frontmatter 元数据 + 正文 markdown，FR1.2）

    struct ItemDetail: Codable, Equatable, Sendable {
        var id: String
        var title: String
        var url: String?
        var site: String?
        var type: String
        var tags: [String]
        var starred: Bool
        var created: Int64
        var description: String?
        var cover: String?
        var hasImage: Bool
        var status: String?
        var author: String?
        var duration: Int?
        var combo: [String]
        /// 用户笔记（frontmatter literal block 原文）
        var note: String
        /// 正文 markdown（原样保留，不重写——与文件树同语义）
        var body: String
    }

    // MARK: 搜索（search 端点：Mac 端执行，权重语义对齐 WikiQuery，FR1.3/FR3）

    struct SearchResponse: Codable, Equatable, Sendable {
        var items: [ItemSummary]
        var page: PageMeta
    }

    // MARK: 标签（tags 端点，FR4.1 · 261122-android-share-capture 增补批）

    struct TagCount: Codable, Equatable, Sendable {
        var tag: String
        var count: Int
    }

    struct TagsResponse: Codable, Equatable, Sendable {
        var tags: [TagCount]
    }

    /// 全库标签聚合计数（纯函数，FR4.1）：count 降序、同数按标签名字典序——
    /// 顺序确定，端侧抽屉照单渲染即可；空标签不入聚合。
    static func tagCounts(of items: [WikiItem]) -> [TagCount] {
        var counts: [String: Int] = [:]
        for item in items {
            for tag in item.tags where !tag.isEmpty {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { TagCount(tag: $0.key, count: $0.value) }
            .sorted {
                if $0.count != $1.count {
                    return $0.count > $1.count
                }
                return $0.tag < $1.tag
            }
    }

    // MARK: 侧栏（sidebar 端点，2026-11-29：手机抽屉与 Mac 侧栏同构）

    /// sidebar 响应：scopes（固定范围 + 来源目录）+「目录」组 +「标签」组——与 Mac 侧栏
    /// （WikiSidebarView）自上而下同序、同一份计数；键名与 Android 端逐字段同名。
    struct SidebarResponse: Codable, Equatable, Sendable {
        var scopes: [SidebarScopeEntry]
        var directories: SidebarDirectorySection
        var tags: SidebarTagSection
    }

    /// 侧栏范围项：id 取 all / starred / inbox / source:<rawValue>；count 为 0 也照样下发
    /// （显示与否端侧自定）。
    struct SidebarScopeEntry: Codable, Equatable, Sendable {
        var id: String
        var title: String
        var count: Int
    }

    /// 「目录」组：title 固定「目录」，items 与 tree 端点同一形状（_inbox 不入树，count 含子目录）。
    struct SidebarDirectorySection: Codable, Equatable, Sendable {
        var title: String
        var items: [TreeNode]
    }

    /// 「标签」组：title 固定「标签」，items 与 Mac 侧栏同一批 topTags（最多 12 个）。
    struct SidebarTagSection: Codable, Equatable, Sendable {
        var title: String
        var items: [TagCount]
    }

    /// 来源目录范围项的 id：`source:` + SourceSection.rawValue——sources / source-items 端点取同一 rawValue
    static func sourceScopeID(_ section: SourceSection) -> String {
        "source:\(section.rawValue)"
    }

    /// 侧栏顶部「微信文章」那一行的 id（2026-12-02）：= 库目录「微信文章」的过滤，同 Mac 侧栏
    static let weixinScopeID = "weixin"

    /// scopes 的唯一顺序（纯函数）：all、starred、inbox、wiki，其后来源按 SourceSection.allCases 依次，最后是微信文章
    /// （与 Mac 侧栏同序）。来源目录那几行不带计数（它们是保存下来的列表，不是库条目），count 恒 0；
    /// 微信文章的 count = 库目录「微信文章」里的条数
    static func sidebarScopeEntries(
        totalCount: Int,
        starredCount: Int,
        inboxCount: Int,
        wikiPageCount: Int = 0,
        weixinCount: Int = 0
    ) -> [SidebarScopeEntry] {
        // Wiki 紧跟待整理（与 Mac 侧栏同序，2026-12-01）；count = 页数
        let fixed = [
            SidebarScopeEntry(id: "all", title: "全部", count: totalCount),
            SidebarScopeEntry(id: "starred", title: "星标", count: starredCount),
            SidebarScopeEntry(id: "inbox", title: "待整理", count: inboxCount),
            SidebarScopeEntry(id: "wiki", title: "Wiki", count: wikiPageCount),
        ]
        let sources = SourceSection.allCases.map { section in
            SidebarScopeEntry(id: sourceScopeID(section), title: section.title, count: 0)
        }
        let weixin = SidebarScopeEntry(id: weixinScopeID, title: CaptureRouting.weixinArticleDirectory, count: weixinCount)
        return fixed + sources + [weixin]
    }

    /// 组装 sidebar 响应（纯函数）：全部 = items.count（即 WikiLibrary.totalCount）；目录树经
    /// treeNode(from:)，「微信文章」不在树里给（Mac 侧栏把它钉在顶部一排，这里同序给进 scopes）；
    /// 标签取 topTags 原序。
    static func sidebarResponse(
        items: [WikiItem],
        tree: [WikiTree.Node],
        topTags: [(tag: String, count: Int)],
        starredCount: Int,
        inboxCount: Int,
        wikiPageCount: Int = 0
    ) -> SidebarResponse {
        SidebarResponse(
            scopes: sidebarScopeEntries(
                totalCount: items.count,
                starredCount: starredCount,
                inboxCount: inboxCount,
                wikiPageCount: wikiPageCount,
                weixinCount: WikiQuery.weixinCount(items)
            ),
            directories: SidebarDirectorySection(
                title: "目录",
                items: tree
                    .filter { $0.path != CaptureRouting.weixinArticleDirectory }
                    .map(treeNode(from:))
            ),
            tags: SidebarTagSection(
                title: "标签",
                items: topTags.map { TagCount(tag: $0.tag, count: $0.count) }
            )
        )
    }

    // MARK: 来源列表（sources / source-items 端点，2026-11-29：手机上看 Mac「同步」保存下来的 B 站 / Dia 列表）

    //
    // 「同步」只把来源的清单与条目保存成快照、不收任何东西（收藏是用户自己点的）；手机端读的就是这份快照——
    // 只读，键名与 Android 端逐字段同名。

    /// sources 响应：B 站、Dia 各自有没有保存的列表、有哪些清单
    struct SourcesResponse: Codable, Equatable, Sendable {
        var sources: [SourceSummary]
    }

    struct SourceSummary: Codable, Equatable, Sendable {
        /// SourceSection.rawValue
        var id: String
        var title: String
        /// Mac 上同步过没有（有没有保存的列表）；没同步过时 shelves 是空的
        var synced: Bool
        var shelves: [SourceShelfSummary]
        /// B 站登录过期 / 没登录（2026-12-01）：Mac 上这个目录换成登录入口、不列清单，手机照样——shelves 给空
        var loginRequired: Bool
        /// 这个来源上一次同步没做成的原因；nil = 上一次做成了，或还没同步过。Mac 在底部胶囊里说，手机照样说
        var syncFailure: String?
    }

    /// 一个来源此刻的同步状态（SourceBrowser 给；手机看到的与 Mac 上一致）
    struct SourceSyncState: Equatable, Sendable {
        var loginRequired = false
        var syncFailure: String?
    }

    struct SourceShelfSummary: Codable, Equatable, Sendable {
        /// 清单 id（source-items 的 shelf 参数原样传回）
        var id: String
        var title: String
        var count: Int
    }

    /// source-items 响应里的一条：保存下来的条目字段 + 这一刻在不在库里
    struct SourceItemSummary: Codable, Equatable, Sendable {
        var id: String
        var title: String
        var url: String
        var isVideo: Bool
        var summary: String?
        var cover: String?
        /// 视频：UP 主
        var author: String?
        /// 视频：秒
        var duration: Int?
        /// 收进库时落的来源标签
        var sourceTag: String
        /// 收藏夹里的子文件夹路径 / 打开的网址所在的 Space
        var origin: String?
        var inLibrary: Bool
        /// 已在库时库里那条的编号（8 位小写 hex），端侧可直接打开它的详情
        var libraryItemID: String?
    }

    struct SourceItemsResponse: Codable, Equatable, Sendable {
        var items: [SourceItemSummary]
        var page: PageMeta
    }

    /// 组装 sources 响应：两个来源按 SourceSection.allCases 排；快照为 nil = 没同步过。
    /// 取快照的闭包是主线程的（快照由 SourceBrowser 持有），所以这个函数本身也在主线程上调
    @MainActor
    static func sourcesResponse(
        snapshots: @MainActor (SourceSection) -> SourceSnapshot?,
        states: @MainActor (SourceSection) -> SourceSyncState = { _ in SourceSyncState() }
    ) -> SourcesResponse {
        SourcesResponse(sources: SourceSection.allCases.map { section in
            sourceSummary(section, snapshot: snapshots(section), state: states(section))
        })
    }

    static func sourceSummary(
        _ section: SourceSection,
        snapshot: SourceSnapshot?,
        state: SourceSyncState = SourceSyncState()
    ) -> SourceSummary {
        SourceSummary(
            id: section.rawValue,
            title: section.title,
            synced: snapshot != nil,
            shelves: state.loginRequired ? [] : snapshot?.shelves.map { shelf in
                SourceShelfSummary(id: shelf.shelf.id, title: shelf.shelf.title, count: shelf.items.count)
            } ?? [],
            loginRequired: state.loginRequired,
            syncFailure: state.syncFailure
        )
    }

    /// 保存的条目 → 下发的一条；`libraryItem` 是库里按同一链接找到的那条（nil = 不在库）
    static func sourceItemSummary(_ item: SourceItem, libraryItem: WikiItem?) -> SourceItemSummary {
        SourceItemSummary(
            id: item.id,
            title: item.title,
            url: item.url,
            isVideo: item.isVideo,
            summary: item.summary,
            cover: item.cover,
            author: item.author,
            duration: item.duration,
            sourceTag: item.sourceTag,
            origin: item.origin,
            inLibrary: libraryItem != nil,
            libraryItemID: libraryItem?.id
        )
    }

    // MARK: Wiki 页（2026-12-01：GET /api/v1/wiki、/api/v1/wiki/<slug>）

    struct WikiPageSummary: Codable, Equatable, Sendable {
        var slug: String
        var title: String
        var summary: String
        /// 更新时间，epoch 秒（与条目的 created 同口径）
        var updated: Int
        var refCount: Int
    }

    struct WikiPagesResponse: Codable, Equatable, Sendable {
        var pages: [WikiPageSummary]
    }

    /// 页里引用的一条：在不在库、库里的标题（端侧列「引用的条目」、点了开详情）
    struct WikiPageRef: Codable, Equatable, Sendable {
        var id: String
        var title: String?
        var inLibrary: Bool
    }

    struct WikiPageResponse: Codable, Equatable, Sendable {
        var slug: String
        var title: String
        var summary: String
        var updated: Int
        /// 已渲染的 markdown：[[id|短名]] 换成 [短名](curator-item://id)，库里没有的标「已不在库」——与 Mac 同一个渲染
        var markdown: String
        var refs: [WikiPageRef]
    }

    static func wikiPageSummary(_ page: WikiPage) -> WikiPageSummary {
        WikiPageSummary(
            slug: page.slug,
            title: page.title,
            summary: page.summary,
            updated: Int(page.updated.timeIntervalSince1970),
            refCount: page.itemRefs.count
        )
    }

    static func wikiPageResponse(_ page: WikiPage, title: (String) -> String?) -> WikiPageResponse {
        WikiPageResponse(
            slug: page.slug,
            title: page.title,
            summary: page.summary,
            updated: Int(page.updated.timeIntervalSince1970),
            markdown: WikiPageRender.markdown(page.body, title: title),
            refs: page.itemRefs.map { id in
                let itemTitle = title(id)
                return WikiPageRef(id: id, title: itemTitle, inLibrary: itemTitle != nil)
            }
        )
    }

    // MARK: 手机写面（FR2.2 · 261122-android-share-capture：POST /api/v1/move）

    /// move 请求体：{id, destDir}——字段 camelCase 与 Android 端逐字段同名。
    struct MoveRequest: Codable, Equatable, Sendable {
        var id: String
        var destDir: String
    }

    /// move 成功响应：{"moved":true,"path":"<相对路径>"}——path 为条目落点
    /// （相对资料库根；与 MCP move 的「已归位 → path」同源语义）。
    struct MoveResult: Codable, Equatable, Sendable {
        var moved: Bool
        var path: String
    }

    // MARK: 投影（WikiItem → DTO；纯函数）

    static func summary(of item: WikiItem) -> ItemSummary {
        ItemSummary(
            id: item.id,
            title: item.title,
            url: item.url,
            site: item.site,
            type: item.type.rawValue,
            tags: item.tags,
            starred: item.starred,
            created: Int64(item.created.timeIntervalSince1970.rounded()),
            description: item.description,
            cover: item.cover,
            hasImage: item.image != nil,
            status: item.status?.rawValue,
            author: item.author,
            duration: item.duration,
            dir: (item.path as NSString).deletingLastPathComponent
        )
    }

    static func detail(of item: WikiItem) -> ItemDetail {
        ItemDetail(
            id: item.id,
            title: item.title,
            url: item.url,
            site: item.site,
            type: item.type.rawValue,
            tags: item.tags,
            starred: item.starred,
            created: Int64(item.created.timeIntervalSince1970.rounded()),
            description: item.description,
            cover: item.cover,
            hasImage: item.image != nil,
            status: item.status?.rawValue,
            author: item.author,
            duration: item.duration,
            combo: item.combo,
            note: item.note,
            body: item.body
        )
    }

    /// WikiTree.Node → TreeNode（含子目录递归；count 已含子目录条目数）
    static func treeNode(from node: WikiTree.Node) -> TreeNode {
        TreeNode(
            name: node.name,
            path: node.path,
            count: node.count,
            children: node.children.map(treeNode(from:))
        )
    }

    // MARK: 分页（FR1.3：移动端口径，默认 50/上限 200，不受 MCP 200/100 截断约束）

    static func paginate<T>(
        _ list: [T], page: Int, pageSize: Int
    ) -> (slice: ArraySlice<T>, meta: PageMeta) {
        let pageSize = max(1, pageSize)
        let page = max(1, page)
        let totalPages = (list.count + pageSize - 1) / pageSize
        let start = (page - 1) * pageSize
        let end = min(start + pageSize, list.count)
        // 越界页（start ≥ count）一律空页——PartialRangeFrom 越界下标会 trap，不用
        let slice: ArraySlice<T> = start < list.count ? list[start ..< end] : []
        let meta = PageMeta(page: page, pageSize: pageSize, total: list.count, totalPages: totalPages)
        return (slice, meta)
    }
}
