import AppKit
import SwiftUI

// MARK: - 知识图谱主视图（两栏骨架：侧栏 | 全宽画布 + 右侧 680pt 浮层详情）

//
// 2026-12-02 脑暴定稿：
// - 顶部用标准件 CapsuleSegmentPicker 切三 Tab：全局版图 / 关联探索 / 盲区发现；
// - 按钮统一系统透明玻璃胶囊（Design.GlassButton），不设全局 tint；
// - 永远不自动替用户选中节点；点节点在右侧 FloatingDetailPanel（680pt）里打开详情，点空白或 Esc 收起。

struct WikiGraphView: View {
    @Environment(WikiLibrary.self) private var library

    @State private var showTags = true
    @State private var includeSameDirectory = false
    @State private var expandedIDs: Set<String> = []
    @State private var snapshot: WikiGraphSnapshot = .empty
    @State private var audit: WikiAuditReport = .init(pageIssues: [], gapClusters: [])
    @State private var positions: [String: CGPoint] = [:]
    @State private var nodeMetrics: [String: WikiGraphLayout.NodeMetrics] = [:]
    @State private var pan: CGSize = .zero
    @State private var zoom: CGFloat = Design.Metrics.graphDefaultZoom
    @State private var selectedID: String?
    /// 在聚集点浮层里点击某条条目时的钻取 ID（保留 selectedID 方便返回）
    @State private var drilledItemID: String?
    @State private var searchText = ""
    @State private var showsFocusPicker = false
    @State private var canvasSize: CGSize = .zero

    private var activeTab: WikiGraphTab {
        library.graphTab
    }

    private var selectedNode: WikiGraphNode? {
        selectedID.flatMap { snapshot.node(id: $0) }
    }

    private var searchMatchIDs: Set<String> {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        return Set(snapshot.nodes.filter {
            $0.title.lowercased().contains(trimmed) || $0.subtitle.lowercased().contains(trimmed)
        }.map(\.id))
    }

    var body: some View {
        ZStack {
            mainBody
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { canvasSize = $0 }
        .modifier(SourceTopBar(fill: Design.Palette.surfaceDetail) {
            topControlBar
        })
        .background(Design.Palette.surfaceDetail)
        .overlay(alignment: .bottomLeading) {
            if !snapshot.isEmpty {
                bottomHintPill
            }
        }
        .overlay(alignment: .trailing) {
            if let panel = floatingDetailContent {
                panel
                    .modifier(FloatingDetailPanel())
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Design.Motion.detailPanel, value: selectedID != nil || drilledItemID != nil)
        .toolbar {
            if #available(macOS 26.0, *) {
                ToolbarItem(placement: .navigation) {
                    ScopeTitleLabel(band: subtitle)
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .navigation) {
                    ScopeTitleLabel(band: subtitle)
                }
            }
        }
        .onKeyPress(.escape) {
            if drilledItemID != nil {
                drilledItemID = nil
                return .handled
            }
            if selectedID != nil {
                selectedID = nil
                return .handled
            }
            if showsFocusPicker {
                showsFocusPicker = false
                return .handled
            }
            return .ignored
        }
        .task(id: rebuildKey) {
            rebuildGraph(fit: true)
        }
        .onChange(of: selectedID) {
            drilledItemID = nil
        }
        .sheet(isPresented: $showsFocusPicker) {
            GraphFocusPickerSheet(
                onSelect: { pickFocus($0) },
                onClose: { showsFocusPicker = false }
            )
        }
        .accessibilityIdentifier("wiki-graph-view")
    }

    private var rebuildKey: String {
        let focusKey = library.graphFocus?.nodeID ?? "none"
        let expKey = expandedIDs.sorted().joined(separator: ",")
        return "\(library.graphRevision)|\(activeTab.rawValue)|\(showTags)|\(includeSameDirectory)|\(focusKey)|\(expKey)"
    }

    private var subtitle: String {
        switch activeTab {
        case .overview:
            "\(library.tree.count) 目录 · \(library.pages.count) 页 Wiki"
        case .explore:
            if let focus = library.graphFocus {
                "围绕 \(focusTitle(focus))"
            } else {
                "选一条藏品或 Wiki 页开始探索"
            }
        case .gaps:
            "\(audit.gapClusters.count) 个待综述盲区 · \(audit.pageIssues.count) 页待更新"
        }
    }

    // MARK: 顶部控制条（标准胶囊分段 + 玻璃胶囊控制按钮）

    private var topControlBar: some View {
        HStack(spacing: Design.Spacing.sm) {
            CapsuleSegmentPicker(
                segments: WikiGraphTab.allCases.map { CapsuleSegment(value: $0, title: $0.title) },
                selection: Binding(
                    get: { library.graphTab },
                    set: { tab in
                        if let tab {
                            selectedID = nil
                            drilledItemID = nil
                            library.graphTab = tab
                        }
                    }
                ),
                identifier: "wiki-graph-tabs"
            )
            Spacer(minLength: Design.Spacing.sm)
            tabControls
            searchBox
            Design.GlassButton("适应视野") {
                fitToView(animated: true)
            }
            .disabled(snapshot.isEmpty)
            .help("缩放并居中显示全部节点")
            .accessibilityIdentifier("wiki-graph-fit")
        }
        .padding(.leading, Design.Metrics.listEdgePadding)
        .padding(.trailing, Design.Metrics.scrollerGutter)
        .padding(.vertical, Design.Metrics.sourceBarVerticalPadding)
    }

    @ViewBuilder
    private var tabControls: some View {
        switch activeTab {
        case .overview:
            Design.GlassButton("主题标签", prominent: showTags) {
                showTags.toggle()
            }
            .help("显示或隐藏跨目录高频内容标签")
            .accessibilityIdentifier("wiki-graph-toggle-tags")
            if !expandedIDs.isEmpty {
                Design.GlassButton("收起展开") {
                    expandedIDs.removeAll()
                }
                .accessibilityIdentifier("wiki-graph-collapse-all")
            }
        case .explore:
            if !library.graphFocusHistory.isEmpty {
                Design.GlassButton("返回上个中心") {
                    selectedID = nil
                    library.stepBackGraphFocus()
                }
                .accessibilityIdentifier("wiki-graph-step-back")
            }
            Design.GlassButton("含同目录", prominent: includeSameDirectory) {
                includeSameDirectory.toggle()
            }
            .help("把同目录近邻也纳入关联探索")
            .accessibilityIdentifier("wiki-graph-toggle-samedir")
            Design.GlassButton(library.graphFocus == nil ? "选择中心…" : "换中心…") {
                showsFocusPicker = true
            }
            .accessibilityIdentifier("wiki-graph-pick-focus")
        case .gaps:
            EmptyView()
        }
    }

    private var searchBox: some View {
        HStack(spacing: Design.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(Design.Font.detailMeta)
                .foregroundStyle(Design.Palette.inkTertiary)
            TextField("定位节点", text: $searchText)
                .textFieldStyle(.plain)
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.ink)
                .onSubmit { focusFirstSearchMatch() }
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(Design.Font.detailMeta)
                        .foregroundStyle(Design.Palette.inkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Design.Spacing.sm)
        .frame(width: Design.Metrics.graphSearchFieldWidth, height: Design.Metrics.searchFieldHeight)
        .background(Design.Palette.raised.opacity(0.6), in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth))
    }

    // MARK: 画布主体 / 空态

    @ViewBuilder
    private var mainBody: some View {
        if !library.hasLoaded {
            // 启动时还没读盘：不说「没有可构图的数据」
            ProgressView()
                .accessibilityLabel("正在加载图谱")
        } else if activeTab == .explore, library.graphFocus == nil {
            EmptyStateView(
                symbol: "point.3.connected.trianglepath.dotted",
                title: "还没有选择探索中心",
                reason: "挑一条藏品或一页 Wiki，以它为中心展开跨目录关联与同页邻域。",
                hint: "也可以在任意条目或 Wiki 详情页右上角点图谱图标直接跳过来。"
            ) {
                Design.GlassButton("选择中心条目或 Wiki…", prominent: true) {
                    showsFocusPicker = true
                }
                .accessibilityIdentifier("wiki-graph-empty-pick")
            }
        } else if snapshot.isEmpty {
            EmptyStateView(
                symbol: activeTab == .gaps ? "checkmark.circle" : "point.3.connected.trianglepath.dotted",
                title: activeTab == .gaps ? "没有发现明显盲区" : "资料库还没有可构图的数据",
                reason: activeTab == .gaps
                    ? "当前 Wiki 页没有断链，也没有达到阈值但尚未写综述的跨目录聚集点。"
                    : "先收录并归位一些条目，图谱会自动根据目录、标签与 Wiki 引用生成。"
            )
        } else {
            GraphCanvasView(
                snapshot: snapshot,
                metrics: nodeMetrics,
                positions: $positions,
                pan: $pan,
                zoom: $zoom,
                selectedID: $selectedID,
                searchMatchIDs: searchMatchIDs,
                onDoubleClick: handleDoubleClick
            )
        }
    }

    // MARK: 底部提示小胶囊

    private var bottomHintPill: some View {
        let hint = switch activeTab {
        case .overview: "双击目录 / Wiki / 标签展开条目 · 滚轮缩放 · 拖拽画布或节点"
        case .explore: "双击邻居节点切为新中心 · 滚轮缩放 · 点空白收起详情"
        case .gaps: "红环 = 缺综述聚集点 · 点节点复制给 agent 的整理提示"
        }
        return HStack(spacing: Design.Spacing.sm) {
            Text("\(snapshot.nodes.count) 节点 · \(snapshot.edges.count) 连线")
                .font(Design.Font.metaMono)
                .foregroundStyle(Design.Palette.ink)
            Text("·")
                .foregroundStyle(Design.Palette.inkTertiary)
            Text(hint)
                .font(Design.Font.detailMeta)
                .foregroundStyle(Design.Palette.inkSecondary)
        }
        .padding(.horizontal, Design.Metrics.graphBottomPillPaddingH)
        .padding(.vertical, Design.Metrics.graphBottomPillPaddingV)
        .background(.regularMaterial, in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth))
        .padding(.leading, Design.Metrics.listEdgePadding)
        .padding(.bottom, Design.Metrics.graphBottomPillInset)
    }

    // MARK: 右侧 680pt 详情浮层（条目与 Wiki 页都是 WikiDetailView，和库里的详情、来源目录的收藏同一个组件）

    private var floatingDetailContent: AnyView? {
        if let itemID = drilledItemID {
            return AnyView(
                WikiDetailView(inspecting: itemID) {
                    Design.GlassButton("返回清单") { drilledItemID = nil }
                    Design.GlassButton("在库中查看") { library.revealItem(id: itemID) }
                }
                .environment(\.showsCaptureButton, false)
                .environment(\.detailInFloatingPanel, true)
            )
        }
        guard let node = selectedNode else { return nil }
        switch node.kind {
        case let .item(id, _):
            return AnyView(
                WikiDetailView(inspecting: id) {
                    Design.GlassButton("在库中查看") { library.revealItem(id: id) }
                    Design.GlassButton("关闭") { selectedID = nil }
                }
                .environment(\.showsCaptureButton, false)
                .environment(\.detailInFloatingPanel, true)
            )
        case let .wiki(slug):
            guard let page = library.page(slug: slug) else { return nil }
            let issue = audit.pageIssues.first { $0.slug == slug }
            return AnyView(
                GraphWikiDetailPanel(
                    page: page,
                    issue: issue,
                    audit: audit,
                    onOpenItem: { drilledItemID = $0 },
                    onOpenWikiPage: { targetSlug in
                        let targetNodeID = WikiGraph.wikiNodeID(targetSlug)
                        if snapshot.node(id: targetNodeID) != nil {
                            selectedID = targetNodeID
                        } else {
                            library.openPage(slug: targetSlug)
                        }
                    },
                    onClose: { selectedID = nil }
                )
            )
        case .directory, .tag, .gap:
            let toggle: (() -> Void)? = activeTab == .overview ? { toggleExpand(node.id) } : nil
            return AnyView(
                GraphClusterDetailView(
                    node: node,
                    audit: audit,
                    onSelectItem: { drilledItemID = $0 },
                    onToggleExpand: toggle,
                    onClose: { selectedID = nil }
                )
            )
        }
    }
}

// MARK: - 构图、双击与视野适配

private extension WikiGraphView {
    func pickFocus(_ focus: WikiGraphFocus) {
        showsFocusPicker = false
        selectedID = nil
        drilledItemID = nil
        library.openInGraph(focus)
    }

    func rebuildGraph(fit: Bool) {
        let newAudit = WikiGraphAudit.build(items: library.items, pages: library.pages)
        audit = newAudit
        let next: WikiGraphSnapshot = switch activeTab {
        case .overview:
            WikiGraph.buildOverview(
                items: library.items,
                pages: library.pages,
                tree: library.tree,
                includeTags: showTags,
                expandedIDs: expandedIDs
            )
        case .explore:
            WikiGraph.buildExplore(
                focus: library.graphFocus,
                items: library.items,
                pages: library.pages,
                tree: library.tree,
                includeSameDirectory: includeSameDirectory
            )
        case .gaps:
            WikiGraphAudit.buildGapsGraph(audit: newAudit, pages: library.pages, tree: library.tree)
        }
        snapshot = next
        nodeMetrics = WikiGraphLayout.metrics(for: next.nodes)
        positions = WikiGraphLayout.compute(snapshot: next, metrics: nodeMetrics)
        if let selectedID, next.node(id: selectedID) == nil {
            self.selectedID = nil
        }
        if fit {
            fitToView(animated: false)
        }
    }

    func handleDoubleClick(_ node: WikiGraphNode) {
        switch activeTab {
        case .overview:
            switch node.kind {
            case .directory, .wiki, .tag:
                toggleExpand(node.id)
            case let .item(id, _):
                library.openInGraph(.item(id))
            case .gap:
                selectedID = node.id
            }
        case .explore:
            switch node.kind {
            case let .item(id, _):
                if library.graphFocus != .item(id) {
                    selectedID = nil
                    library.openInGraph(.item(id))
                }
            case let .wiki(slug):
                if library.graphFocus != .wiki(slug) {
                    selectedID = nil
                    library.openInGraph(.wiki(slug))
                }
            default:
                selectedID = node.id
            }
        case .gaps:
            selectedID = node.id
        }
    }

    func toggleExpand(_ nodeID: String) {
        if expandedIDs.contains(nodeID) {
            expandedIDs.remove(nodeID)
        } else {
            expandedIDs.insert(nodeID)
        }
    }

    func focusFirstSearchMatch() {
        guard let first = snapshot.nodes.first(where: { searchMatchIDs.contains($0.id) }),
              let world = positions[first.id]
        else { return }
        let targetZoom = max(zoom, 1.0)
        withAnimation(.easeInOut(duration: 0.25)) {
            zoom = targetZoom
            pan = CGSize(width: -world.x * targetZoom, height: -world.y * targetZoom)
        }
    }

    func fitToView(animated: Bool) {
        guard !positions.isEmpty else { return }
        let bounds = WikiGraphLayout.boundingBox(positions: positions, snapshot: snapshot, metrics: nodeMetrics)
        let viewW = max(canvasSize.width - Design.Metrics.graphViewportMargin * 2, 480)
        let viewH = max(canvasSize.height - Design.Metrics.graphViewportMargin * 2 - Design.Metrics.graphBottomPillInset * 2, 360)
        let scaleX = viewW / max(bounds.width, 1)
        let scaleY = viewH / max(bounds.height, 1)
        let nextZoom = min(max(min(scaleX, scaleY), Design.Metrics.graphFitZoomMin), Design.Metrics.graphFitZoomMax)
        let nextPan = CGSize(width: -bounds.midX * nextZoom, height: -bounds.midY * nextZoom)
        if animated {
            withAnimation(.easeInOut(duration: 0.28)) {
                zoom = nextZoom
                pan = nextPan
            }
        } else {
            zoom = nextZoom
            pan = nextPan
        }
    }

    func focusTitle(_ focus: WikiGraphFocus) -> String {
        switch focus {
        case let .item(id):
            library.item(id: id).map(WikiGraph.shortLabel(for:)) ?? id
        case let .wiki(slug):
            library.page(slug: slug)?.title ?? slug
        }
    }
}
