@testable import Curator
import XCTest

// MARK: - 知识图谱（2026-12-02）：页互链、Tab 1/2/3 构图、巡检审计、布局确定性与导航

final class WikiGraphTests: XCTestCase {
    private func sampleItem(
        id: String,
        title: String,
        path: String,
        tags: [String] = [],
        starred: Bool = false,
        created: Date = Date(timeIntervalSince1970: 1_764_500_000)
    ) -> WikiItem {
        WikiItem(
            id: id,
            title: title,
            url: "https://example.com/\(id)",
            type: .product,
            tags: tags,
            starred: starred,
            created: created,
            path: path
        )
    }

    // MARK: Wiki 页互链 [[wiki:slug|显示名]]

    func testPageRefsParseDeduplicateAndRender() throws {
        let body = "详见 [[wiki:agent-记忆库|记忆综述]] 与 [[wiki:编码-agent]]，重复 [[wiki:agent-记忆库]]，非法 [[wiki:../bad]]"
        XCTAssertEqual(WikiPageCodec.pageRefs(in: body), ["agent-记忆库", "编码-agent"])

        let pages = ["agent-记忆库": "Agent 记忆库"]
        let rendered = WikiPageRender.markdown(
            body,
            title: { _ in nil },
            pageTitle: { pages[$0] }
        )
        let expectedURL = try XCTUnwrap(MarkdownHTML.wikiPageURL(slug: "agent-记忆库"))
        XCTAssertEqual(MarkdownHTML.wikiPageSlug(from: expectedURL), "agent-记忆库")
        XCTAssertTrue(rendered.contains("[记忆综述](\(expectedURL.absoluteString))"))
        XCTAssertTrue(rendered.contains("~~编码-agent~~（页已不存在）"))

        XCTAssertEqual(
            MarkdownHTML.navigationDecision(
                url: expectedURL,
                isLinkActivation: true,
                isPendingDocumentLoad: false,
                documentURL: nil,
                base: nil
            ),
            .openExternally(expectedURL)
        )
    }

    // MARK: Tab 1 全局版图与双击按需展开

    func testOverviewBuildsDirectoryWikiAndCrossTagNodesWithExpansion() {
        var items: [WikiItem] = []
        for idx in 0 ..< 5 {
            items.append(sampleItem(
                id: String(format: "a000000%x", idx),
                title: "AI 本地工具 \(idx)",
                path: "AI/工具/item-\(idx).md",
                tags: ["本地优先", "产品"]
            ))
        }
        for idx in 0 ..< 5 {
            items.append(sampleItem(
                id: String(format: "b000000%x", idx),
                title: "macOS 应用 \(idx)",
                path: "应用/macOS/item-\(idx).md",
                tags: ["本地优先", "书签/工具"]
            ))
        }
        let tree = WikiTree.build(from: items)
        let pageA = WikiPage(
            slug: "agent-记忆库",
            title: "Agent 记忆库",
            summary: "综述",
            updated: Date(timeIntervalSince1970: 1_764_500_000),
            body: "[[a0000000]] [[b0000000]] 参见 [[wiki:本地工具]]"
        )
        let pageB = WikiPage(
            slug: "本地工具",
            title: "本地工具",
            summary: "本地优先",
            updated: Date(timeIntervalSince1970: 1_764_500_000),
            body: "[[b0000001]]"
        )

        let collapsed = WikiGraph.buildOverview(
            items: items,
            pages: [pageA, pageB],
            tree: tree,
            includeTags: true,
            expandedIDs: []
        )
        XCTAssertNotNil(collapsed.node(id: WikiGraph.dirNodeID("AI")))
        XCTAssertNotNil(collapsed.node(id: WikiGraph.dirNodeID("应用")))
        XCTAssertNotNil(collapsed.node(id: WikiGraph.wikiNodeID("agent-记忆库")))
        XCTAssertNotNil(collapsed.node(id: WikiGraph.tagNodeID("本地优先")), "跨两目录且 >= 8 条的内容标签入图")
        XCTAssertNil(collapsed.node(id: WikiGraph.tagNodeID("产品")), "泛类型噪音标签被过滤")
        XCTAssertNil(collapsed.node(id: WikiGraph.tagNodeID("书签/工具")), "来源前缀标签被过滤")
        XCTAssertTrue(collapsed.edges.contains { $0.kind == .wikiLink }, "两页互链生成 wikiLink 边")
        XCTAssertFalse(collapsed.nodes.contains {
            if case .item = $0.kind {
                true
            } else {
                false
            }
        }, "未展开时不含条目节点")

        let expanded = WikiGraph.buildOverview(
            items: items,
            pages: [pageA, pageB],
            tree: tree,
            includeTags: false,
            expandedIDs: [WikiGraph.dirNodeID("AI")]
        )
        XCTAssertNil(expanded.node(id: WikiGraph.tagNodeID("本地优先")), "关闭标签开关时不画标签节点")
        XCTAssertTrue(expanded.nodes.contains { $0.id == WikiGraph.itemNodeID("a0000000") }, "双击展开目录后出现条目节点")
    }

    // MARK: Tab 2 关联探索（IDF 跨目录加权 + 同目录开关 + 永不自动选）

    func testExploreReturnsEmptyWithoutFocusAndRanksCrossDirectoryMatches() {
        let items = [
            sampleItem(id: "11111111", title: "中心项目", path: "AI/框架/a.md", tags: ["MCP", "本地优先"]),
            sampleItem(id: "22222222", title: "跨目录强相关", path: "开发/工具/b.md", tags: ["MCP", "本地优先"]),
            sampleItem(id: "33333333", title: "同目录近邻", path: "AI/框架/c.md", tags: ["其他"]),
        ]
        let tree = WikiTree.build(from: items)
        let page = WikiPage(
            slug: "mcp-综述",
            title: "MCP 综述",
            summary: "",
            updated: .now,
            body: "[[11111111]]"
        )

        XCTAssertTrue(
            WikiGraph.buildExplore(focus: nil, items: items, pages: [page], tree: tree, includeSameDirectory: false).isEmpty,
            "未选中心时必须空图，不自动替用户选"
        )

        let withoutSameDir = WikiGraph.buildExplore(
            focus: .item("11111111"),
            items: items,
            pages: [page],
            tree: tree,
            includeSameDirectory: false
        )
        XCTAssertNotNil(withoutSameDir.node(id: WikiGraph.wikiNodeID("mcp-综述")))
        XCTAssertNotNil(withoutSameDir.node(id: WikiGraph.itemNodeID("22222222")))
        XCTAssertNil(withoutSameDir.node(id: WikiGraph.itemNodeID("33333333")), "默认不含同目录无强标签近邻")

        let withSameDir = WikiGraph.buildExplore(
            focus: .item("11111111"),
            items: items,
            pages: [page],
            tree: tree,
            includeSameDirectory: true
        )
        XCTAssertNotNil(withSameDir.node(id: WikiGraph.itemNodeID("33333333")), "开启含同目录后出现同目录近邻")
    }

    // MARK: Tab 3 盲区发现与巡检（断链 / 过时 / 跨目录盲区）

    func testAuditDetectsBrokenRefsStaleCandidatesAndGapClusters() {
        let oldDate = Date(timeIntervalSince1970: 1_764_000_000)
        let newDate = Date(timeIntervalSince1970: 1_765_000_000)
        var items: [WikiItem] = [
            sampleItem(id: "aaaa0001", title: "记忆 A", path: "AI/框架/a1.md", tags: ["记忆引擎", "自托管"], created: oldDate),
            sampleItem(id: "aaaa0002", title: "记忆 B", path: "AI/框架/a2.md", tags: ["记忆引擎", "自托管"], created: oldDate),
            sampleItem(id: "aaaa0003", title: "新记忆 C", path: "AI/框架/a3.md", tags: ["记忆引擎", "自托管"], created: newDate),
        ]
        for idx in 0 ..< 5 {
            items.append(sampleItem(
                id: String(format: "c000000%x", idx),
                title: "自托管 AI \(idx)",
                path: "AI/工具/s-\(idx).md",
                tags: ["自托管"],
                created: oldDate
            ))
            items.append(sampleItem(
                id: String(format: "d000000%x", idx),
                title: "自托管服务 \(idx)",
                path: "开发/后端/s-\(idx).md",
                tags: ["自托管"],
                created: oldDate
            ))
        }

        let page = WikiPage(
            slug: "agent-记忆库",
            title: "Agent 记忆库",
            summary: "记忆综述",
            updated: Date(timeIntervalSince1970: 1_764_500_000),
            body: "[[aaaa0001]] [[aaaa0002]] [[deadbeef]] [[wiki:不存在的页]]"
        )

        let report = WikiGraphAudit.build(items: items, pages: [page])
        XCTAssertEqual(report.pageIssues.count, 1)
        XCTAssertEqual(report.pageIssues.first?.missingItemIDs, ["deadbeef"])
        XCTAssertEqual(report.pageIssues.first?.missingPageSlugs, ["不存在的页"])
        XCTAssertEqual(report.pageIssues.first?.staleCandidateIDs, ["aaaa0003"])
        XCTAssertTrue(report.gapClusters.contains { $0.tag == "自托管" && $0.directoryCount >= 2 })

        let itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let markdown = report.markdownReport(itemsByID: itemsByID)
        XCTAssertTrue(markdown.contains("deadbeef"))
        XCTAssertTrue(markdown.contains("不存在的页"))
        XCTAssertTrue(markdown.contains("#自托管"))
    }

    /// 2026-12-24 用户：「点击图谱直接闪退」——编号相同的条目混进来时，三个视图都要照常出图，每条只画一次
    func testDuplicateIDsDoNotCrashAnyView() {
        let sorted = sampleItem(id: "4bdfb282", title: "Furl", path: "应用/系统/furl.md", tags: ["系统工具", "开源替代"])
        let leftover = sampleItem(id: "4bdfb282", title: "Furl", path: "_inbox/furl.md", tags: ["系统工具", "开源替代"])
        let other = sampleItem(id: "22222222", title: "同类", path: "开发/工具/b.md", tags: ["系统工具", "开源替代"])
        let items = [sorted, leftover, other]
        let tree = WikiTree.build(from: items)
        let page = WikiPage(slug: "磁盘清理", title: "磁盘清理", summary: "", updated: .now, body: "[[4bdfb282]]")

        let audit = WikiGraphAudit.build(items: items, pages: [page])
        let snapshots = [
            WikiGraph.buildOverview(
                items: items,
                pages: [page],
                tree: tree,
                includeTags: true,
                expandedIDs: [WikiGraph.dirNodeID("应用")]
            ),
            WikiGraph.buildExplore(
                focus: .item("4bdfb282"),
                items: items,
                pages: [page],
                tree: tree,
                includeSameDirectory: true
            ),
            WikiGraph.buildExplore(focus: .wiki("磁盘清理"), items: items, pages: [page], tree: tree, includeSameDirectory: true),
            WikiGraphAudit.buildGapsGraph(audit: audit, pages: [page], tree: tree),
        ]

        XCTAssertEqual(audit.pageIssues.first?.missingItemIDs ?? [], [])
        for snapshot in snapshots {
            let ids = snapshot.nodes.map(\.id)
            XCTAssertFalse(ids.isEmpty)
            XCTAssertEqual(ids.count, Set(ids).count, "同一条只画一次")
        }
        XCTAssertEqual(WikiGraph.itemsByID(items)["4bdfb282"]?.path, sorted.path, "认排在前面的那一条")
    }

    // MARK: 节点尺寸跟文字走、不跟数量；布局确定性与不重叠

    /// 2026-12-02 用户：「节点重点是文字, 而不是数量」——胶囊宽高由名字决定，条目数只影响名字后面那串小字
    func testNodeSizeFollowsTextNotCount() {
        func directory(_ title: String, _ weight: Int) -> WikiGraphNode {
            WikiGraphNode(id: "dir:\(title)", kind: .directory(path: title, tintIndex: 0), title: title, subtitle: "", weight: weight)
        }
        let small = WikiGraphLayout.metrics(for: directory("AI", 12))
        let huge = WikiGraphLayout.metrics(for: directory("AI", 9999))
        XCTAssertEqual(small.size.height, huge.size.height)
        XCTAssertEqual(small.titleWidth, huge.titleWidth)
        XCTAssertLessThan(abs(small.size.width - huge.size.width), 24, "数量只让后面的数字变宽，不撑大名字")
        XCTAssertEqual(small.count, "12 条")
        XCTAssertEqual(huge.count, "9999 条")

        XCTAssertGreaterThan(WikiGraphLayout.metrics(for: directory("安全隐私", 12)).titleWidth, small.titleWidth, "名字越长胶囊越宽")
        XCTAssertGreaterThan(WikiGraphLayout.Tier.primary.titleSize, WikiGraphLayout.countTextSize, "名字比数字大")
        XCTAssertNil(WikiGraphLayout.metrics(for: WikiGraph.makeItemNode(sampleItem(id: "11111111", title: "x", path: "AI/a.md"), tintMap: [:])).count)
    }

    func testLayoutIsDeterministicAndFinite() {
        let snapshot = WikiGraphSnapshot(
            nodes: [
                WikiGraphNode(id: "dir:AI", kind: .directory(path: "AI", tintIndex: 0), title: "AI", subtitle: "100 条", weight: 100),
                WikiGraphNode(id: "dir:开发", kind: .directory(path: "开发", tintIndex: 1), title: "开发", subtitle: "50 条", weight: 50),
                WikiGraphNode(id: "wiki:mem", kind: .wiki(slug: "mem"), title: "记忆库", subtitle: "引用 10 条", weight: 10),
            ],
            edges: [
                WikiGraphEdge(id: "e1", source: "wiki:mem", target: "dir:AI", kind: .wikiRef, weight: 8),
                WikiGraphEdge(id: "e2", source: "wiki:mem", target: "dir:开发", kind: .wikiRef, weight: 2),
            ]
        )
        let metrics = WikiGraphLayout.metrics(for: snapshot.nodes)
        let first = WikiGraphLayout.compute(snapshot: snapshot, metrics: metrics)
        let second = WikiGraphLayout.compute(snapshot: snapshot, metrics: metrics)
        XCTAssertEqual(first, second, "相同输入必须算出完全一致的稳定坐标")
        for point in first.values {
            XCTAssertTrue(point.x.isFinite && point.y.isFinite)
        }
        let box = WikiGraphLayout.boundingBox(positions: first, snapshot: snapshot, metrics: metrics)
        XCTAssertGreaterThan(box.width, 0)
        XCTAssertGreaterThan(box.height, 0)
    }

    /// 胶囊不叠在一起：静止后任意两个胶囊的净空都达标（归一化距离 ≥ 1）
    func testPillsKeepClearanceAtRest() throws {
        let snapshot = syntheticOverview()
        let metrics = WikiGraphLayout.metrics(for: snapshot.nodes)
        let positions = WikiGraphLayout.compute(snapshot: snapshot, metrics: metrics)
        let nodes = snapshot.nodes
        XCTAssertGreaterThan(nodes.count, 20)
        for i in 0 ..< nodes.count {
            for j in (i + 1) ..< nodes.count {
                let a = try XCTUnwrap(positions[nodes[i].id])
                let b = try XCTUnwrap(positions[nodes[j].id])
                let sa = try XCTUnwrap(metrics[nodes[i].id]).size
                let sb = try XCTUnwrap(metrics[nodes[j].id]).size
                let reachX = (sa.width + sb.width) / 2 + Design.Metrics.graphNodeClearanceH
                let reachY = (sa.height + sb.height) / 2 + Design.Metrics.graphNodeClearanceV
                let distance = hypot((a.x - b.x) / reachX, (a.y - b.y) / reachY)
                XCTAssertGreaterThanOrEqual(distance, 0.98, "「\(nodes[i].title)」与「\(nodes[j].title)」叠在一起")
            }
        }
    }

    /// 5 个目录 × 6 个跨目录标签 + 1 页 Wiki，展开「AI」——目录、标签、Wiki 页、条目四种胶囊都有
    private func syntheticOverview() -> WikiGraphSnapshot {
        let directories = ["AI", "应用", "开发", "安全隐私", "影音"]
        let tags = ["隐私", "自动化", "本地优先", "MCP", "设计", "自托管"]
        var items: [WikiItem] = []
        var index = 0
        for (d, directory) in directories.enumerated() {
            for (t, tag) in tags.enumerated() where (d + t) % 3 != 0 {
                for n in 0 ..< 3 {
                    items.append(sampleItem(id: String(format: "%08x", index), title: "项目 \(directory) \(tag) \(n)", path: "\(directory)/工具/item-\(index).md", tags: [tag]))
                    index += 1
                }
            }
        }
        let tree = WikiTree.build(from: items)
        let page = WikiPage(slug: "综述", title: "跨目录综述", summary: "", updated: .now, body: items.prefix(6).map { "[[\($0.id)]]" }.joined(separator: " "))
        return WikiGraph.buildOverview(items: items, pages: [page], tree: tree, includeTags: true, expandedIDs: [WikiGraph.dirNodeID("AI")])
    }
}

@MainActor
final class WikiGraphNavigationAndMCPTests: XCTestCase {
    func testScopeTitleAndOpenInGraphHistory() throws {
        XCTAssertEqual(WikiQuery.Scope.graph.title, "图谱")
        let base = FileManager.default.temporaryDirectory
            .appending(path: "curator-graph-\(UUID().uuidString)", directoryHint: .isDirectory)
        let root = base.appending(path: "wiki", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let library = WikiLibrary(root: root, proposalStore: PendingProposalStore(fileURL: base.appending(path: "p.jsonl")))
        library.refresh()

        library.openInGraph(.item("11111111"))
        XCTAssertEqual(library.scope, .graph)
        XCTAssertEqual(library.graphTab, .explore)
        XCTAssertEqual(library.graphFocus, .item("11111111"))
        XCTAssertTrue(library.graphFocusHistory.isEmpty)

        library.openInGraph(.wiki("agent-记忆库"))
        XCTAssertEqual(library.graphFocus, .wiki("agent-记忆库"))
        XCTAssertEqual(library.graphFocusHistory, [.item("11111111")])

        library.stepBackGraphFocus()
        XCTAssertEqual(library.graphFocus, .item("11111111"))
        XCTAssertTrue(library.graphFocusHistory.isEmpty)
    }

    func testMCPWikiAuditReturnsReport() throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "curator-audit-mcp-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let library = WikiLibrary(root: dir, proposalStore: PendingProposalStore(fileURL: dir.appending(path: "p.jsonl")))
        library.refresh()
        _ = try library.writePage(slug: "demo", title: "演示页", summary: "s", body: "引用失效 [[deadbeef]]")

        let (text, isError) = WikiMCPTools.wikiAudit([:], in: library)
        XCTAssertFalse(isError)
        XCTAssertTrue(text.contains("deadbeef"))
        XCTAssertTrue(text.contains("demo"))
    }
}
