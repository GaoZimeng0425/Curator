import Foundation

// MARK: - Tab 2 · 关联探索（顺藤摸瓜：Wiki 强关联 + IDF 跨目录标签 + 可选同目录近邻）

nonisolated extension WikiGraph {
    static func buildExplore(
        focus: WikiGraphFocus?,
        items: [WikiItem],
        pages: [WikiPage],
        tree: [WikiTree.Node],
        includeSameDirectory: Bool
    ) -> WikiGraphSnapshot {
        guard let focus else { return .empty }
        let tintMap = directoryTintMap(tree: tree)
        let items = distinct(items)
        let itemsByID = WikiGraph.itemsByID(items)

        switch focus {
        case let .item(centerID):
            guard let center = itemsByID[centerID] else { return .empty }
            return buildExploreForItem(
                center: center,
                items: items,
                itemsByID: itemsByID,
                pages: pages,
                tintMap: tintMap,
                includeSameDirectory: includeSameDirectory
            )
        case let .wiki(slug):
            guard let center = pages.first(where: { $0.slug == slug }) else { return .empty }
            return buildExploreForWiki(center: center, itemsByID: itemsByID, pages: pages, tintMap: tintMap)
        }
    }

    private struct ExploreContext {
        let items: [WikiItem]
        let itemsByID: [String: WikiItem]
        let pages: [WikiPage]
        let tintMap: [String: Int]
        let includeSameDirectory: Bool
    }

    private struct TagMatchCandidate {
        let item: WikiItem
        let score: Double
        let sharedTags: [String]
    }

    private static func buildExploreForItem(
        center: WikiItem,
        items: [WikiItem],
        itemsByID: [String: WikiItem],
        pages: [WikiPage],
        tintMap: [String: Int],
        includeSameDirectory: Bool
    ) -> WikiGraphSnapshot {
        let context = ExploreContext(
            items: items,
            itemsByID: itemsByID,
            pages: pages,
            tintMap: tintMap,
            includeSameDirectory: includeSameDirectory
        )
        var nodes: [WikiGraphNode] = [makeItemNode(center, tintMap: tintMap, isCenter: true)]
        var edges: [WikiGraphEdge] = []
        var addedIDs: Set<String> = [itemNodeID(center.id)]

        appendWikiNeighbors(of: center, context: context, nodes: &nodes, edges: &edges, addedIDs: &addedIDs)
        appendTagNeighbors(of: center, context: context, nodes: &nodes, edges: &edges, addedIDs: &addedIDs)
        if includeSameDirectory {
            appendSameDirectoryNeighbors(of: center, context: context, nodes: &nodes, edges: &edges, addedIDs: &addedIDs)
        }
        return WikiGraphSnapshot(nodes: nodes, edges: edges)
    }

    private static func appendWikiNeighbors(
        of center: WikiItem,
        context: ExploreContext,
        nodes: inout [WikiGraphNode],
        edges: inout [WikiGraphEdge],
        addedIDs: inout Set<String>
    ) {
        let relatedPages = context.pages.filter { $0.itemRefs.contains(center.id) }
        var coWikiCount = 0
        for page in relatedPages {
            let pageID = wikiNodeID(page.slug)
            if addedIDs.insert(pageID).inserted {
                nodes.append(WikiGraphNode(
                    id: pageID,
                    kind: .wiki(slug: page.slug),
                    title: nodeTitle(page.title, maxLength: 18),
                    subtitle: "引用 \(page.itemRefs.count) 条",
                    weight: page.itemRefs.count
                ))
            }
            edges.append(WikiGraphEdge(
                id: "ew:\(center.id)->\(page.slug)",
                source: itemNodeID(center.id),
                target: pageID,
                kind: .wikiRef,
                weight: 3.0,
                label: "收录于此页"
            ))
            for peerID in page.itemRefs where peerID != center.id && coWikiCount < 12 {
                guard let peer = context.itemsByID[peerID] else { continue }
                let peerNode = makeItemNode(peer, tintMap: context.tintMap)
                if addedIDs.insert(peerNode.id).inserted {
                    nodes.append(peerNode)
                }
                edges.append(WikiGraphEdge(
                    id: "ewp:\(page.slug)->\(peer.id)",
                    source: pageID,
                    target: peerNode.id,
                    kind: .wikiRef,
                    weight: 1.5
                ))
                coWikiCount += 1
            }
        }
    }

    private static func appendTagNeighbors(
        of center: WikiItem,
        context: ExploreContext,
        nodes: inout [WikiGraphNode],
        edges: inout [WikiGraphEdge],
        addedIDs: inout Set<String>
    ) {
        let centerTags = Set(center.tags.filter(isContentTag))
        guard !centerTags.isEmpty else { return }
        let docFreq = contentTagFrequency(items: context.items)
        let centerTop = topDirectory(of: center.path)
        let centerParent = (center.path as NSString).deletingLastPathComponent

        var scored: [TagMatchCandidate] = []
        for candidate in context.items where candidate.id != center.id {
            let sameDir = (candidate.path as NSString).deletingLastPathComponent == centerParent
            if sameDir, !context.includeSameDirectory {
                continue
            }
            let shared = candidate.tags.filter { centerTags.contains($0) }
            guard !shared.isEmpty else { continue }
            var score = shared.reduce(0.0) { acc, tag in
                let df = docFreq[tag, default: 1]
                let idf = 1.0 / log2(Double(df) + 2.0)
                return acc + idf * (df > 220 ? 0.35 : 1.0)
            }
            if shared.count >= 2 {
                score *= 1.35
            }
            if topDirectory(of: candidate.path) != centerTop {
                score *= 1.3
            }
            if score >= 0.14 {
                scored.append(TagMatchCandidate(item: candidate, score: score, sharedTags: shared))
            }
        }

        scored.sort { lhs, rhs in
            abs(lhs.score - rhs.score) > 0.001 ? lhs.score > rhs.score : lhs.item.created > rhs.item.created
        }
        for match in scored.prefix(16) {
            let node = makeItemNode(match.item, tintMap: context.tintMap)
            if addedIDs.insert(node.id).inserted {
                nodes.append(node)
            }
            let edgeID = "et:\(center.id)->\(match.item.id)"
            if !edges.contains(where: { $0.id == edgeID }) {
                edges.append(WikiGraphEdge(
                    id: edgeID,
                    source: itemNodeID(center.id),
                    target: node.id,
                    kind: .tagMatch,
                    weight: max(0.8, match.score * 4.0),
                    label: match.sharedTags.prefix(2).map { "#\($0)" }.joined(separator: " ")
                ))
            }
        }
    }

    private static func appendSameDirectoryNeighbors(
        of center: WikiItem,
        context: ExploreContext,
        nodes: inout [WikiGraphNode],
        edges: inout [WikiGraphEdge],
        addedIDs: inout Set<String>
    ) {
        let centerParent = (center.path as NSString).deletingLastPathComponent
        guard centerParent != ".", !centerParent.isEmpty, centerParent != "_inbox" else { return }
        let peers = prioritizedItems(
            context.items.filter {
                $0.id != center.id
                    && ($0.path as NSString).deletingLastPathComponent == centerParent
                    && !addedIDs.contains(itemNodeID($0.id))
            },
            limit: 8
        )
        for peer in peers {
            let node = makeItemNode(peer, tintMap: context.tintMap)
            if addedIDs.insert(node.id).inserted {
                nodes.append(node)
            }
            edges.append(WikiGraphEdge(
                id: "ed:\(center.id)->\(peer.id)",
                source: itemNodeID(center.id),
                target: node.id,
                kind: .sameDirectory,
                weight: 1.0,
                label: "同目录"
            ))
        }
    }

    private static func buildExploreForWiki(
        center: WikiPage,
        itemsByID: [String: WikiItem],
        pages: [WikiPage],
        tintMap: [String: Int]
    ) -> WikiGraphSnapshot {
        let centerID = wikiNodeID(center.slug)
        var nodes: [WikiGraphNode] = [
            WikiGraphNode(
                id: centerID,
                kind: .wiki(slug: center.slug),
                title: nodeTitle(center.title, maxLength: 18),
                subtitle: "引用 \(center.itemRefs.count) 条",
                weight: center.itemRefs.count,
                isCenter: true
            ),
        ]
        var edges: [WikiGraphEdge] = []
        var addedIDs: Set<String> = [centerID]

        for itemID in center.itemRefs.prefix(44) {
            guard let item = itemsByID[itemID] else { continue }
            let node = makeItemNode(item, tintMap: tintMap)
            if addedIDs.insert(node.id).inserted {
                nodes.append(node)
            }
            edges.append(WikiGraphEdge(
                id: "wi:\(center.slug)->\(item.id)",
                source: centerID,
                target: node.id,
                kind: .wikiRef,
                weight: 1.6
            ))
        }

        let centerRefSet = Set(center.itemRefs)
        for other in pages where other.slug != center.slug {
            let directLink = center.pageRefs.contains(other.slug) || other.pageRefs.contains(center.slug)
            let sharedCount = centerRefSet.intersection(other.itemRefs).count
            guard directLink || sharedCount >= 2 else { continue }
            let otherID = wikiNodeID(other.slug)
            if addedIDs.insert(otherID).inserted {
                nodes.append(WikiGraphNode(
                    id: otherID,
                    kind: .wiki(slug: other.slug),
                    title: nodeTitle(other.title, maxLength: 18),
                    subtitle: "引用 \(other.itemRefs.count) 条",
                    weight: other.itemRefs.count
                ))
            }
            edges.append(WikiGraphEdge(
                id: "wp:\(center.slug)->\(other.slug)",
                source: centerID,
                target: otherID,
                kind: .wikiLink,
                weight: directLink ? 3.0 : Double(sharedCount),
                label: directLink ? "页互链" : "共享 \(sharedCount) 条"
            ))
        }

        return WikiGraphSnapshot(nodes: nodes, edges: edges)
    }
}
