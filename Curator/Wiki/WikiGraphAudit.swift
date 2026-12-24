import Foundation

// MARK: - Wiki 巡检与图谱盲区（Tab 3「盲区发现」与 MCP wiki_audit 的唯一事实来源）

//
// 2026-12-02 脑暴定稿：把图谱盲区和 Wiki 巡检合成一套算法，同时驱动两处：
// 1. App 图谱 Tab 3：高亮缺综述的跨目录聚集点与有断链/新进条目的已有 Wiki 页，点开一键复制给 agent 的整理提示；
// 2. MCP 工具 `wiki_audit`：agent 直接拿到同一份 markdown 巡检报告。

nonisolated struct WikiAuditReport: Equatable, Sendable {
    struct DirectoryShare: Equatable, Hashable, Sendable {
        let directory: String
        let count: Int
    }

    /// 已有 Wiki 页的巡检问题（断链 / 页写完后库里又进了相关新条目）
    struct PageIssue: Identifiable, Equatable, Sendable {
        let slug: String
        let title: String
        let missingItemIDs: [String]
        let missingPageSlugs: [String]
        let staleCandidateIDs: [String]

        var id: String {
            slug
        }

        var totalIssueCount: Int {
            missingItemIDs.count + missingPageSlugs.count + staleCandidateIDs.count
        }
    }

    /// 攒够量、跨多个目录、但尚未被 Wiki 综述页覆盖的主题聚集点
    struct GapCluster: Identifiable, Equatable, Sendable {
        let tag: String
        let itemCount: Int
        let directoryCount: Int
        let coveredByWikiCount: Int
        let directoryBreakdown: [DirectoryShare]
        let itemIDs: [String]

        var id: String {
            tag
        }
    }

    let pageIssues: [PageIssue]
    let gapClusters: [GapCluster]

    var totalIssueCount: Int {
        pageIssues.count + gapClusters.count
    }

    /// 为一个缺综述聚集点生成可直接粘贴给 agent 的整理提示
    func agentPrompt(for cluster: GapCluster, itemsByID: [String: WikiItem]) -> String {
        let dirs = cluster.directoryBreakdown.prefix(4).map { "\($0.directory)（\($0.count) 条）" }.joined(separator: "、")
        let samples = cluster.itemIDs.prefix(8).compactMap { id -> String? in
            guard let item = itemsByID[id] else { return nil }
            return "- [[\(id)|\(WikiGraph.shortLabel(for: item))]]"
        }.joined(separator: "\n")
        return """
        请帮我基于 Curator 资料库里关于「\(cluster.tag)」的 \(cluster.itemCount) 条藏品（横跨 \(cluster.directoryCount) 个目录：\(dirs)），整理一篇 Wiki 综述页并写入 `_wiki/`。
        请先用 Curator MCP 的 `wiki_list` 确认没有重名页，再按标签/关键词 `search` 并 `get` 相关条目，按做法分类、横向对比、给出怎么选的建议，条目统一写成 `[[8 位 id|短名]]`，有相关旧页用 `[[wiki:slug|页名]]` 互链，最后用 `wiki_write` 保存。

        部分代表条目：
        \(samples)
        """
    }

    /// 为一个存在断链或过时的 Wiki 页生成给 agent 的更新提示
    func agentPrompt(for issue: PageIssue, itemsByID: [String: WikiItem]) -> String {
        var parts = ["请帮我巡检并更新 Curator 的 Wiki 页 `\(issue.slug)`（「\(issue.title)」）："]
        if !issue.missingItemIDs.isEmpty {
            parts.append("- 清理或替换已不在库的条目引用：" + issue.missingItemIDs.map { "`\($0)`" }.joined(separator: "、"))
        }
        if !issue.missingPageSlugs.isEmpty {
            parts.append("- 修正不存在的 Wiki 页互链：" + issue.missingPageSlugs.map { "`\($0)`" }.joined(separator: "、"))
        }
        if !issue.staleCandidateIDs.isEmpty {
            let list = issue.staleCandidateIDs.prefix(8).compactMap { id -> String? in
                guard let item = itemsByID[id] else { return nil }
                return "  - `\(id)` \(WikiGraph.shortLabel(for: item))"
            }.joined(separator: "\n")
            parts.append("- 核对以下新进/未收入的相关条目，合适的补进该页：\n\(list)")
        }
        parts.append("请先 `wiki_read(slug: \"\(issue.slug)\")` 读原文，再用 `get` 查看候选条目，最后用 `wiki_write` 写回完整的新版本。")
        return parts.joined(separator: "\n")
    }

    /// MCP `wiki_audit` 返回的 markdown 报告
    func markdownReport(itemsByID: [String: WikiItem]) -> String {
        var lines = ["# Wiki 巡检与图谱盲区报告"]
        lines.append("")
        lines.append("## 一、已有 Wiki 页巡检（\(pageIssues.count) 页有待处理项）")
        if pageIssues.isEmpty {
            lines.append("全部 Wiki 页目前无断链、无明显遗漏的新进相关条目。")
        } else {
            for issue in pageIssues {
                var detail: [String] = []
                if !issue.missingItemIDs.isEmpty {
                    detail.append("失效条目引用 \(issue.missingItemIDs.count) 处（" + issue.missingItemIDs.map { "`\($0)`" }.joined(separator: "、") + "）")
                }
                if !issue.missingPageSlugs.isEmpty {
                    detail.append("失效页互链 \(issue.missingPageSlugs.count) 处（" + issue.missingPageSlugs.map { "`\($0)`" }.joined(separator: "、") + "）")
                }
                if !issue.staleCandidateIDs.isEmpty {
                    let preview = issue.staleCandidateIDs.prefix(5).compactMap { id -> String? in
                        guard let item = itemsByID[id] else { return "`\(id)`" }
                        return "`\(id)` \(WikiGraph.shortLabel(for: item))"
                    }.joined(separator: "、")
                    detail.append("新进未收录相关条目 \(issue.staleCandidateIDs.count) 条（如 \(preview)）")
                }
                lines.append("- `\(issue.slug)` · **\(issue.title)**：" + detail.joined(separator: "；"))
            }
        }

        lines.append("")
        lines.append("## 二、缺综述的跨目录聚集点（Top \(gapClusters.count)）")
        if gapClusters.isEmpty {
            lines.append("暂未发现需要补充综述页的跨目录高密度聚集点。")
        } else {
            for cluster in gapClusters {
                let dirs = cluster.directoryBreakdown.prefix(3).map { "\($0.directory) \($0.count)" }.joined(separator: " / ")
                let coveredNote = cluster.coveredByWikiCount > 0 ? "，已有 Wiki 覆盖 \(cluster.coveredByWikiCount) 条" : ""
                lines.append("- **#\(cluster.tag)**：\(cluster.itemCount) 条，横跨 \(cluster.directoryCount) 个目录（\(dirs)）\(coveredNote)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

nonisolated enum WikiGraphAudit {
    static func build(items: [WikiItem], pages: [WikiPage], maxGaps: Int = 18) -> WikiAuditReport {
        let items = WikiGraph.distinct(items)
        let itemsByID = WikiGraph.itemsByID(items)
        let pageSlugs = Set(pages.map(\.slug))
        let docFreq = WikiGraph.contentTagFrequency(items: items)

        let pageIssues = inspectPages(pages: pages, items: items, itemsByID: itemsByID, pageSlugs: pageSlugs, docFreq: docFreq)
        let gapClusters = detectGapClusters(items: items, pages: pages, limit: maxGaps)
        return WikiAuditReport(pageIssues: pageIssues, gapClusters: gapClusters)
    }

    /// Tab 3 画布快照：盲区主题大球 + 有问题的 Wiki 页 + 它们横跨的一级目录背景球
    static func buildGapsGraph(
        audit: WikiAuditReport,
        pages: [WikiPage],
        tree: [WikiTree.Node]
    ) -> WikiGraphSnapshot {
        let tintMap = WikiGraph.directoryTintMap(tree: tree)
        var nodes: [WikiGraphNode] = []
        var edges: [WikiGraphEdge] = []
        var addedIDs = Set<String>()
        var referencedDirs = Set<String>()

        func addNode(_ node: WikiGraphNode) {
            if addedIDs.insert(node.id).inserted {
                nodes.append(node)
            }
        }

        // 1. 缺综述盲区节点
        for cluster in audit.gapClusters {
            let gapID = WikiGraph.gapNodeID(cluster.tag)
            addNode(WikiGraphNode(
                id: gapID,
                kind: .gap(tag: cluster.tag),
                title: "#\(cluster.tag)",
                subtitle: "跨 \(cluster.directoryCount) 目录 · \(cluster.itemCount) 条待综述",
                weight: cluster.itemCount,
                issueCount: cluster.itemCount
            ))
            for share in cluster.directoryBreakdown.prefix(4) where tintMap[share.directory] != nil {
                referencedDirs.insert(share.directory)
                edges.append(WikiGraphEdge(
                    id: "gs:\(cluster.tag)->\(share.directory)",
                    source: gapID,
                    target: WikiGraph.dirNodeID(share.directory),
                    kind: .gapSpan,
                    weight: Double(share.count),
                    label: "\(share.count) 条"
                ))
            }
        }

        // 2. 已有 Wiki 页（有问题的带 issueCount 高亮，健康的安静保留作参照）
        let issueBySlug = Dictionary(uniqueKeysWithValues: audit.pageIssues.map { ($0.slug, $0) })
        for page in pages {
            let issue = issueBySlug[page.slug]
            let count = issue?.totalIssueCount ?? 0
            let subtitle = count > 0 ? "\(count) 处待更新" : "已覆盖 · 引用 \(page.itemRefs.count) 条"
            addNode(WikiGraphNode(
                id: WikiGraph.wikiNodeID(page.slug),
                kind: .wiki(slug: page.slug),
                title: WikiGraph.nodeTitle(page.title, maxLength: 18),
                subtitle: subtitle,
                weight: page.itemRefs.count,
                issueCount: count
            ))
        }

        // 3. 被盲区横跨的一级目录作为空间参照
        for (index, dir) in tree.enumerated() where referencedDirs.contains(dir.path) {
            addNode(WikiGraphNode(
                id: WikiGraph.dirNodeID(dir.path),
                kind: .directory(path: dir.path, tintIndex: index),
                title: dir.name,
                subtitle: "\(dir.count) 条",
                weight: dir.count,
                topDirectory: dir.path
            ))
        }

        return WikiGraphSnapshot(nodes: nodes, edges: edges)
    }

    // MARK: 内部算法

    private static func inspectPages(
        pages: [WikiPage],
        items: [WikiItem],
        itemsByID: [String: WikiItem],
        pageSlugs: Set<String>,
        docFreq: [String: Int]
    ) -> [WikiAuditReport.PageIssue] {
        var issues: [WikiAuditReport.PageIssue] = []
        for page in pages {
            let missingItems = page.itemRefs.filter { itemsByID[$0] == nil }
            let missingPages = page.pageRefs.filter { !pageSlugs.contains($0) }
            let staleIDs = findStaleCandidates(for: page, items: items, itemsByID: itemsByID, docFreq: docFreq)
            if !missingItems.isEmpty || !missingPages.isEmpty || !staleIDs.isEmpty {
                issues.append(WikiAuditReport.PageIssue(
                    slug: page.slug,
                    title: WikiGraph.nodeTitle(page.title, maxLength: 18),
                    missingItemIDs: missingItems,
                    missingPageSlugs: missingPages,
                    staleCandidateIDs: staleIDs
                ))
            }
        }
        return issues.sorted { $0.totalIssueCount > $1.totalIssueCount }
    }

    /// 找出「在这页写完后又新进来的相关条目」：统计该页已引用条目的特征标签，匹配更新日期晚于页更新时间的未收录条目
    private static func findStaleCandidates(
        for page: WikiPage,
        items: [WikiItem],
        itemsByID: [String: WikiItem],
        docFreq: [String: Int]
    ) -> [String] {
        let refSet = Set(page.itemRefs)
        var tagHits: [String: Int] = [:]
        for id in page.itemRefs {
            guard let item = itemsByID[id] else { continue }
            for tag in Set(item.tags) where WikiGraph.isContentTag(tag) && docFreq[tag, default: 999] <= 120 {
                tagHits[tag, default: 0] += 1
            }
        }
        let signatureTags = Set(
            tagHits.filter { $0.value >= 2 }
                .sorted { $0.value > $1.value }
                .prefix(6)
                .map(\.key)
        )
        guard !signatureTags.isEmpty else { return [] }

        return items.filter { item in
            guard !refSet.contains(item.id), item.created > page.updated else { return false }
            let matched = item.tags.filter { signatureTags.contains($0) }
            return matched.count >= 2 || matched.contains(where: { docFreq[$0, default: 999] <= 45 })
        }
        .prefix(15)
        .map(\.id)
    }

    private static func detectGapClusters(
        items: [WikiItem],
        pages: [WikiPage],
        limit: Int
    ) -> [WikiAuditReport.GapCluster] {
        let wikiCoveredIDs = Set(pages.flatMap(\.itemRefs))
        let pageTitlesLower = pages.map { ($0.title + " " + $0.slug).lowercased() }

        var tagItems: [String: [WikiItem]] = [:]
        for item in items {
            for tag in Set(item.tags) where WikiGraph.isContentTag(tag) {
                tagItems[tag, default: []].append(item)
            }
        }

        var scored: [(cluster: WikiAuditReport.GapCluster, score: Double)] = []
        for (tag, members) in tagItems {
            let total = members.count
            guard total >= 8, total <= 160 else { continue }

            var dirCounts: [String: Int] = [:]
            for item in members {
                let dir = WikiGraph.topDirectory(of: item.path) ?? "待整理"
                dirCounts[dir, default: 0] += 1
            }
            let formalDirs = dirCounts.filter { $0.key != "待整理" && $0.value >= 2 }
            guard formalDirs.count >= 2 else { continue }

            let covered = members.filter { wikiCoveredIDs.contains($0.id) }.count
            let coverageRatio = Double(covered) / Double(total)
            // 如果已有同名页且覆盖率高，不再视作盲区
            let hasNamedPage = pageTitlesLower.contains { $0.contains(tag.lowercased()) }
            if coverageRatio >= 0.35 || (hasNamedPage && coverageRatio >= 0.2) {
                continue
            }

            let breakdown = dirCounts
                .sorted { $0.value > $1.value }
                .map { WikiAuditReport.DirectoryShare(directory: $0.key, count: $0.value) }
            let sortedIDs = members
                .sorted { ($0.starred ? 1 : 0, $0.created) > ($1.starred ? 1 : 0, $1.created) }
                .map(\.id)
            let cluster = WikiAuditReport.GapCluster(
                tag: tag,
                itemCount: total,
                directoryCount: formalDirs.count,
                coveredByWikiCount: covered,
                directoryBreakdown: breakdown,
                itemIDs: sortedIDs
            )
            let score = Double(formalDirs.count) * log2(Double(total) + 1.0) * (1.0 - coverageRatio)
            scored.append((cluster, score))
        }

        return scored
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map(\.cluster)
    }
}
