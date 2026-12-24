import Foundation

// MARK: - 知识图谱纯模型与构图引擎（Tab 1 全局版图 / Tab 2 关联探索；Tab 3 见 WikiGraphAudit）

//
// 2026-12-02 脑暴定稿：
// - 全部从内存里的 WikiLibrary（items / pages / tree）派生，不另存图数据库，不破坏文件树事实来源；
// - Tab 1 全局版图：一级目录大球（沿用侧栏 10 色）+ Wiki 主题页（品牌琥珀）+ 可选跨目录高频主题标签，
//   双击节点原地展开/收起条目，避免 1,300+ 点毛线球；
// - Tab 2 关联探索：围绕中心条目或 Wiki 页展开 1 跳邻域（Wiki 强关联 + IDF 加权跨目录标签 + 可选同目录）；
// - Tab 3 盲区发现：与 MCP wiki_audit 共用同一套审计算法，见 WikiGraphAudit.swift。

nonisolated enum WikiGraphTab: String, CaseIterable, Hashable, Sendable {
    case overview
    case explore
    case gaps

    var title: String {
        switch self {
        case .overview: "全局版图"
        case .explore: "关联探索"
        case .gaps: "盲区发现"
        }
    }
}

nonisolated enum WikiGraphFocus: Equatable, Hashable, Sendable {
    case item(String)
    case wiki(String)

    var nodeID: String {
        switch self {
        case let .item(id): WikiGraph.itemNodeID(id)
        case let .wiki(slug): WikiGraph.wikiNodeID(slug)
        }
    }
}

nonisolated struct WikiGraphNode: Identifiable, Equatable, Hashable, Sendable {
    enum Kind: Equatable, Hashable, Sendable {
        case directory(path: String, tintIndex: Int)
        case wiki(slug: String)
        case tag(name: String)
        case item(id: String, tintIndex: Int?)
        case gap(tag: String)
    }

    let id: String
    let kind: Kind
    let title: String
    let subtitle: String
    /// 驱动节点视觉半径的体量权重（条目数 / 引用数等）
    let weight: Int
    /// Tab 1 中该聚类节点是否已双击展开
    var isExpanded: Bool = false
    /// Tab 2 中的中心节点
    var isCenter: Bool = false
    /// Tab 3 中的问题计数（断链 + 待补充新条目；> 0 时节点高亮提示）
    var issueCount: Int = 0
    /// 所属一级目录（用于分组染色与提示）
    var topDirectory: String?
}

nonisolated struct WikiGraphEdge: Identifiable, Equatable, Hashable, Sendable {
    enum Kind: String, Equatable, Hashable, Sendable {
        /// Wiki 页 ↔ 条目 / 目录
        case wikiRef
        /// Wiki 页 ↔ Wiki 页互链
        case wikiLink
        /// 主题标签 ↔ 一级目录
        case directoryCross
        /// 精准共享标签关联
        case tagMatch
        /// 同目录近邻
        case sameDirectory
        /// Tab 1 双击展开挂出的条目边
        case expandedMember
        /// Tab 3 盲区主题 ↔ 横跨目录
        case gapSpan
    }

    let id: String
    let source: String
    let target: String
    let kind: Kind
    let weight: Double
    var label: String?
}

nonisolated struct WikiGraphSnapshot: Equatable, Sendable {
    let nodes: [WikiGraphNode]
    let edges: [WikiGraphEdge]

    static let empty = WikiGraphSnapshot(nodes: [], edges: [])

    var isEmpty: Bool {
        nodes.isEmpty
    }

    func node(id: String) -> WikiGraphNode? {
        nodes.first { $0.id == id }
    }

    /// 节点的 1 跳邻居集合（含自身）
    func neighborhood(of nodeID: String) -> Set<String> {
        var result: Set<String> = [nodeID]
        for edge in edges {
            if edge.source == nodeID {
                result.insert(edge.target)
            } else if edge.target == nodeID {
                result.insert(edge.source)
            }
        }
        return result
    }
}

// MARK: - 构图纯函数

nonisolated enum WikiGraph {
    /// 来源前缀与泛类型/站点标签不参与知识主题关联与盲区计算
    private static let noisePrefixes = ["书签/", "B站收藏夹/", "Dia/"]
    private static let noiseTags: Set<String> = [
        "产品", "文章", "视频", "文字", "稍后再看", "同步",
        "github", "GitHub", "bilibili", "B站",
        "Product Hunt", "producthunt", "微信", "公众号",
    ]

    static func dirNodeID(_ path: String) -> String {
        "dir:\(path)"
    }

    static func wikiNodeID(_ slug: String) -> String {
        "wiki:\(slug)"
    }

    static func tagNodeID(_ name: String) -> String {
        "tag:\(name)"
    }

    static func itemNodeID(_ id: String) -> String {
        "item:\(id)"
    }

    static func gapNodeID(_ tag: String) -> String {
        "gap:\(tag)"
    }

    static func isContentTag(_ tag: String) -> Bool {
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !noiseTags.contains(trimmed) else { return false }
        return !noisePrefixes.contains(where: { trimmed.hasPrefix($0) })
    }

    /// 条目所属的一级目录；`_inbox` 与根目录散件返回 nil
    static func topDirectory(of itemPath: String) -> String? {
        guard !itemPath.hasPrefix("_inbox/"), itemPath != "_inbox" else { return nil }
        let parent = (itemPath as NSString).deletingLastPathComponent
        guard parent != ".", !parent.isEmpty else { return nil }
        return parent.split(separator: "/").first.map(String.init)
    }

    /// 与侧栏目录树同次序的色板索引映射
    static func directoryTintMap(tree: [WikiTree.Node]) -> [String: Int] {
        var map: [String: Int] = [:]
        for (index, node) in tree.enumerated() {
            map[node.path] = index
        }
        return map
    }

    static func shortLabel(for item: WikiItem) -> String {
        let short = WikiPageRender.shortTitle(item.title)
        if short.count <= 26 {
            return short
        }
        return String(short.prefix(24)) + "…"
    }

    /// 节点胶囊里的名字：胶囊跟着文字变宽，名字过长会把画面撑开，所以截短
    static func nodeTitle(_ title: String, maxLength: Int) -> String {
        guard title.count > maxLength else { return title }
        return String(title.prefix(maxLength - 1)) + "…"
    }

    // MARK: 编号相同的条目

    /// 构图前先去掉编号重复的条目，只留排在前面的那一条（与 `WikiLibrary.item(id:)` 同一口径）。
    /// 资料库读盘时已经保证一个编号一条（FileStore.scan），这里再兜一层：重复一旦漏进来，
    /// 按「编号不会重复」建索引会让整个应用闪退（2026-12-24 点「图谱」闪退，库里有 6 对编号相同的文件）
    static func distinct(_ items: [WikiItem]) -> [WikiItem] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }

    /// 编号 → 条目；编号重复时同上，只认第一条
    static func itemsByID(_ items: [WikiItem]) -> [String: WikiItem] {
        Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: Tab 1 · 全局版图（分层聚合 + 按需双击展开）

    static func buildOverview(
        items: [WikiItem],
        pages: [WikiPage],
        tree: [WikiTree.Node],
        includeTags: Bool,
        expandedIDs: Set<String>
    ) -> WikiGraphSnapshot {
        let tintMap = directoryTintMap(tree: tree)
        let items = distinct(items)
        let itemsByID = WikiGraph.itemsByID(items)
        let pageSlugs = Set(pages.map(\.slug))
        var nodes: [WikiGraphNode] = []
        var edges: [WikiGraphEdge] = []
        var addedNodeIDs = Set<String>()

        func appendNode(_ node: WikiGraphNode) {
            if addedNodeIDs.insert(node.id).inserted {
                nodes.append(node)
            }
        }

        // 1. 一级目录大球
        for (index, dir) in tree.enumerated() {
            let id = dirNodeID(dir.path)
            appendNode(WikiGraphNode(
                id: id,
                kind: .directory(path: dir.path, tintIndex: index),
                title: dir.name,
                subtitle: "\(dir.count) 条",
                weight: dir.count,
                isExpanded: expandedIDs.contains(id),
                topDirectory: dir.path
            ))
        }

        // 2. Wiki 主题页 + 跨目录引用边 + 页间互链
        for page in pages {
            let id = wikiNodeID(page.slug)
            appendNode(WikiGraphNode(
                id: id,
                kind: .wiki(slug: page.slug),
                title: nodeTitle(page.title, maxLength: 18),
                subtitle: "引用 \(page.itemRefs.count) 条",
                weight: page.itemRefs.count,
                isExpanded: expandedIDs.contains(id)
            ))
            var dirCounts: [String: Int] = [:]
            for itemID in page.itemRefs {
                if let item = itemsByID[itemID], let top = topDirectory(of: item.path), tintMap[top] != nil {
                    dirCounts[top, default: 0] += 1
                }
            }
            for (dir, count) in dirCounts.sorted(by: { $0.value > $1.value }) {
                edges.append(WikiGraphEdge(
                    id: "wr:\(page.slug)->\(dir)",
                    source: id,
                    target: dirNodeID(dir),
                    kind: .wikiRef,
                    weight: Double(count),
                    label: "\(count) 条"
                ))
            }
            for targetSlug in page.pageRefs where targetSlug != page.slug && pageSlugs.contains(targetSlug) {
                let key = [page.slug, targetSlug].sorted().joined(separator: "<->")
                let edgeID = "wl:\(key)"
                if !edges.contains(where: { $0.id == edgeID }) {
                    edges.append(WikiGraphEdge(
                        id: edgeID,
                        source: id,
                        target: wikiNodeID(targetSlug),
                        kind: .wikiLink,
                        weight: 3.0,
                        label: "互链"
                    ))
                }
            }
        }

        // 3. 可选：跨目录核心主题标签
        if includeTags {
            appendCoreTags(items: items, tintMap: tintMap, expandedIDs: expandedIDs, appendNode: appendNode, edges: &edges)
        }

        // 4. 双击展开的条目成员
        if !expandedIDs.isEmpty {
            appendExpandedMembers(
                expandedIDs: expandedIDs,
                items: items,
                itemsByID: itemsByID,
                pages: pages,
                tintMap: tintMap,
                appendNode: appendNode,
                edges: &edges
            )
        }

        return WikiGraphSnapshot(nodes: nodes, edges: edges)
    }

    private static func appendCoreTags(
        items: [WikiItem],
        tintMap: [String: Int],
        expandedIDs: Set<String>,
        appendNode: (WikiGraphNode) -> Void,
        edges: inout [WikiGraphEdge]
    ) {
        var tagDirCounts: [String: [String: Int]] = [:]
        var tagTotals: [String: Int] = [:]
        for item in items {
            let top = topDirectory(of: item.path)
            for tag in Set(item.tags) where isContentTag(tag) {
                tagTotals[tag, default: 0] += 1
                if let top, tintMap[top] != nil {
                    tagDirCounts[tag, default: [:]][top, default: 0] += 1
                }
            }
        }

        let candidates = tagTotals.compactMap { tag, total -> (tag: String, total: Int, dirs: [(String, Int)])? in
            guard total >= 8, total <= 160 else { return nil }
            let dirs = (tagDirCounts[tag] ?? [:]).filter { $0.value >= 2 }.sorted { $0.value > $1.value }
            guard dirs.count >= 2 else { return nil }
            return (tag, total, dirs)
        }
        .sorted { lhs, rhs in
            if lhs.dirs.count != rhs.dirs.count {
                return lhs.dirs.count > rhs.dirs.count
            }
            return lhs.total > rhs.total
        }
        .prefix(16)

        for entry in candidates {
            let id = tagNodeID(entry.tag)
            appendNode(WikiGraphNode(
                id: id,
                kind: .tag(name: entry.tag),
                title: "#\(entry.tag)",
                subtitle: "跨 \(entry.dirs.count) 目录 · \(entry.total) 条",
                weight: entry.total,
                isExpanded: expandedIDs.contains(id)
            ))
            for (dir, count) in entry.dirs.prefix(4) {
                edges.append(WikiGraphEdge(
                    id: "tc:\(entry.tag)->\(dir)",
                    source: id,
                    target: dirNodeID(dir),
                    kind: .directoryCross,
                    weight: Double(count),
                    label: "\(count) 条"
                ))
            }
        }
    }

    private static func appendExpandedMembers(
        expandedIDs: Set<String>,
        items: [WikiItem],
        itemsByID: [String: WikiItem],
        pages: [WikiPage],
        tintMap: [String: Int],
        appendNode: (WikiGraphNode) -> Void,
        edges: inout [WikiGraphEdge]
    ) {
        let memberCap = 32
        for expandedID in expandedIDs.sorted() {
            if expandedID.hasPrefix("dir:") {
                let dir = String(expandedID.dropFirst(4))
                let members = prioritizedItems(
                    items.filter { WikiQuery.directoryMatches($0.path, directory: dir) },
                    limit: memberCap
                )
                for item in members {
                    let itemNode = makeItemNode(item, tintMap: tintMap)
                    appendNode(itemNode)
                    edges.append(WikiGraphEdge(
                        id: "ex:\(expandedID)->\(item.id)",
                        source: expandedID,
                        target: itemNode.id,
                        kind: .expandedMember,
                        weight: 1.0
                    ))
                }
            } else if expandedID.hasPrefix("wiki:") {
                let slug = String(expandedID.dropFirst(5))
                guard let page = pages.first(where: { $0.slug == slug }) else { continue }
                let members = page.itemRefs.compactMap { itemsByID[$0] }.prefix(40)
                for item in members {
                    let itemNode = makeItemNode(item, tintMap: tintMap)
                    appendNode(itemNode)
                    edges.append(WikiGraphEdge(
                        id: "ex:\(expandedID)->\(item.id)",
                        source: expandedID,
                        target: itemNode.id,
                        kind: .wikiRef,
                        weight: 1.5
                    ))
                }
            } else if expandedID.hasPrefix("tag:") {
                let tag = String(expandedID.dropFirst(4))
                let members = prioritizedItems(items.filter { $0.tags.contains(tag) }, limit: memberCap)
                for item in members {
                    let itemNode = makeItemNode(item, tintMap: tintMap)
                    appendNode(itemNode)
                    edges.append(WikiGraphEdge(
                        id: "ex:\(expandedID)->\(item.id)",
                        source: expandedID,
                        target: itemNode.id,
                        kind: .expandedMember,
                        weight: 1.0
                    ))
                }
            }
        }
    }

    // MARK: 内部工具

    static func makeItemNode(_ item: WikiItem, tintMap: [String: Int], isCenter: Bool = false) -> WikiGraphNode {
        let top = topDirectory(of: item.path)
        let dirLabel = (item.path as NSString).deletingLastPathComponent
        let subtitle = dirLabel == "_inbox" ? "待整理" : (dirLabel == "." ? "根目录" : dirLabel)
        return WikiGraphNode(
            id: itemNodeID(item.id),
            kind: .item(id: item.id, tintIndex: top.flatMap { tintMap[$0] }),
            title: nodeTitle(shortLabel(for: item), maxLength: 16),
            subtitle: subtitle,
            weight: item.starred ? 6 : 3,
            isCenter: isCenter,
            topDirectory: top
        )
    }

    static func contentTagFrequency(items: [WikiItem]) -> [String: Int] {
        var freq: [String: Int] = [:]
        for item in items {
            for tag in Set(item.tags) where isContentTag(tag) {
                freq[tag, default: 0] += 1
            }
        }
        return freq
    }

    static func prioritizedItems(_ items: [WikiItem], limit: Int) -> [WikiItem] {
        items.sorted { lhs, rhs in
            if lhs.starred != rhs.starred {
                return lhs.starred
            }
            return lhs.created > rhs.created
        }
        .prefix(limit)
        .map(\.self)
    }
}
