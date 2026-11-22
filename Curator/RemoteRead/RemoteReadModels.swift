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
            duration: item.duration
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
