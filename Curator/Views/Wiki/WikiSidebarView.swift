import AppKit
import SwiftUI

// MARK: - 侧栏（系统 List 骨架 · 自定行内容 · 无常显三角）

//
// 2026-11-14 样板：行为与尺寸交给系统 sidebar List（选中胶囊、失焦变灰、↑↓ 键、行高跟随
// 「系统设置 › 外观 › 侧栏图标大小」、悬停不铺色），视觉只在行内容上做取舍：
// - 分组标题自绘（系统折叠箭头比标题字还大，不协调）：标题保持系统分组标题字号，
//   箭头缩到比标题小一档、与目录行箭头同尺寸，只在悬停时浮现，且右缘让出滚动条；
// - 不用 OutlineGroup——它的左侧常显三角是用户明确不要的；
// - 行内容自排（图标尺寸与图文间距由令牌决定，不吃系统 Label 的图标槽）；
// - 目录树自己平铺展开：缩进表达层级，折叠箭头同样只在悬停行时出现在右侧；
// - 计数用系统 `.badge`，0 自动隐藏；只有「待整理 / 待确认」染强调色，其余一律系统次级灰。

struct WikiSidebarView: View {
    @Environment(WikiLibrary.self) private var library

    @State private var showFailures = false
    @State private var showPendingConfirm = false
    @State private var directoriesExpanded = true
    @State private var tagsExpanded = false
    /// 展开的目录路径，换行分隔（2026-11-26 用户裁决，requirements §5.0 P5）：默认只显示一级目录，
    /// 展开状态按目录记住、重启后保留；节点按 path 认领状态，目录改名 / 删掉后残留的路径无害
    @AppStorage("sidebar.expandedDirectories") private var expandedDirectoriesRaw = ""

    var body: some View {
        List(selection: scopeSelection) {
            Section {
                scopeRow(
                    "全部",
                    symbol: "tray.full",
                    tint: Design.Palette.scopeAll,
                    scope: .all,
                    count: library.totalCount
                )
                scopeRow(
                    "星标",
                    symbol: "star",
                    tint: Design.Palette.star,
                    scope: .starred,
                    count: library.starredCount
                )
                scopeRow(
                    "待整理",
                    symbol: "tray.and.arrow.down",
                    tint: Design.Palette.scopeInbox,
                    scope: .inbox,
                    count: library.inboxCount
                )
                // Wiki（2026-12-01 用户裁决入口名）：agent 写的主题页；计数 = 页数
                scopeRow(
                    "Wiki",
                    symbol: "book.pages",
                    tint: Design.Palette.scopeWiki,
                    scope: .wiki,
                    count: library.pages.count
                )
                // 知识图谱（2026-12-02）：全局版图 / 关联探索 / 盲区发现；视图入口不带计数
                SidebarRowLabel(
                    title: "图谱",
                    symbol: "point.3.connected.trianglepath.dotted",
                    tint: Design.Palette.scopeGraph
                )
                .tag(WikiQuery.Scope.graph)
                .accessibilityLabel("图谱")
                .accessibilityIdentifier("wiki-scope-图谱")
                // 来源目录（2026-11-28 用户改主意）：B 站 / Dia 各一个目录，取代原来的「同步」一行——
                // 进去是网格 + 详情，可多选收藏（SourceBrowserView）
                ForEach(SourceSection.allCases, id: \.self) { section in
                    SidebarRowLabel(title: section.title, symbol: section.symbol, tint: section.tint)
                        .tag(WikiQuery.Scope.source(section))
                        .accessibilityLabel(section.title)
                        .accessibilityIdentifier("wiki-scope-source-\(section.rawValue)")
                }
                // 微信文章（2026-12-02 用户裁决，原话「增加一个目录, 和 github 同级, weixin 文章」）：
                // 公众号文章所在的库目录，入口钉在来源目录后面、与它们同级；「目录」树里不再重复列它
                scopeRow(
                    CaptureRouting.weixinArticleDirectory,
                    symbol: "newspaper",
                    tint: Design.Palette.scopeWeixin,
                    scope: .weixin,
                    count: library.weixinCount
                )
                if !library.pendingProposals.isEmpty {
                    pendingRow(count: library.pendingProposals.count)
                }
            }

            Section {
                if directoriesExpanded {
                    directoryRows
                }
            } header: {
                SidebarSectionHeader(title: "目录", isExpanded: $directoriesExpanded)
            }
            .collapsible(false)

            Section {
                if tagsExpanded {
                    tagRows
                }
            } header: {
                SidebarSectionHeader(title: "标签", isExpanded: $tagsExpanded)
            }
            .collapsible(false)
        }
        .listStyle(.sidebar)
        // 方向 3（2026-11-26）：侧栏是三档分层面里最深的一档，不再透出系统侧栏玻璃
        .scrollContentBackground(.hidden)
        .background(Design.Palette.surfaceSidebar)
        .onChange(of: library.scope, initial: true) { _, scope in
            revealAncestors(of: scope)
        }
        // 底=系统 sidebar 材质（NavigationSplitView 自带）：工具栏与滚动区同一种材质，随窗口焦点变灰
        .sheet(isPresented: $showPendingConfirm) {
            PendingConfirmSheet()
        }
        .alert("没有列出来的文件", isPresented: $showFailures) {
            Button("打开资料库目录") { NSWorkspace.shared.open(library.root) }
            Button("好", role: .cancel) {}
        } message: {
            Text(failureDetail())
        }
        .navigationSplitViewColumnWidth(
            min: Design.Metrics.sidebarMinWidth,
            ideal: Design.Metrics.sidebarIdealWidth,
            max: Design.Metrics.sidebarMaxWidth
        )
    }

    // MARK: 分组内容

    @ViewBuilder
    private var directoryRows: some View {
        if library.tree.isEmpty {
            Text("让 agent 整理「待整理」后，目录会出现在这里")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .selectionDisabled()
        } else {
            let expanded = expandedDirectories
            ForEach(visibleDirectories, id: \.node.path) { entry in
                DirectoryRow(
                    node: entry.node,
                    depth: entry.depth,
                    tint: entry.tint,
                    isExpanded: expanded.contains(entry.node.path),
                    toggle: { toggleDirectory(entry.node.path) }
                )
                .tag(WikiQuery.Scope.directory(entry.node.path))
            }
        }
        if !library.failures.isEmpty {
            failureRow(count: library.failures.count)
        }
    }

    private var tagRows: some View {
        ForEach(library.topTags, id: \.tag) { entry in
            SidebarRowLabel(title: entry.tag, symbol: "number")
                .badge(entry.count)
                .tag(WikiQuery.Scope.tag(entry.tag))
                .accessibilityLabel("#\(entry.tag)，\(entry.count) 条")
                .accessibilityIdentifier("wiki-scope-tag-\(entry.tag)")
        }
    }

    // MARK: 选中 ↔ 资料库范围

    /// List 的选中直接映射 `library.scope`；不可选的动作行（待确认 / 解析失败）不带 tag，
    /// 点击它们不会把选中清成 nil——nil 一律忽略，范围永远有值。
    private var scopeSelection: Binding<WikiQuery.Scope?> {
        Binding(
            get: { library.scope },
            set: { newValue in
                if let newValue {
                    library.scope = newValue
                }
            }
        )
    }

    // MARK: 行

    private func scopeRow(
        _ title: String,
        symbol: String,
        tint: Color,
        scope: WikiQuery.Scope,
        count: Int
    ) -> some View {
        SidebarRowLabel(title: title, symbol: symbol, tint: tint)
            .badge(badgeText(count, highlighted: scope == .inbox))
            .tag(scope)
            .accessibilityLabel("\(title)，\(count) 条")
            .accessibilityIdentifier("wiki-scope-\(title)")
    }

    private func pendingRow(count: Int) -> some View {
        Button {
            showPendingConfirm = true
        } label: {
            SidebarRowLabel(title: "待确认", symbol: "questionmark.bubble", tint: Design.Palette.accent)
                .badge(badgeText(count, highlighted: true))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("待确认，\(count) 条")
        .accessibilityIdentifier("wiki-scope-待确认")
    }

    private func failureRow(count: Int) -> some View {
        Button {
            showFailures = true
        } label: {
            SidebarRowLabel(
                title: "\(count) 个文件没有列出来",
                symbol: "exclamationmark.triangle.fill",
                tint: Design.Palette.danger
            )
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(count) 个文件没有列出来，查看详情")
        .accessibilityIdentifier("wiki-parse-failures")
    }

    /// 只有需要处理的计数（待整理 / 待确认）染强调色；0 返回 nil 让系统隐藏角标。
    private func badgeText(_ count: Int, highlighted: Bool) -> Text? {
        guard count > 0 else { return nil }
        let text = Text("\(count)")
        // 显式用项目的强调色，不写 `.tint`（那会跟系统强调色走，本机是蓝——2026-11-29 用户：「去掉」）
        return highlighted ? text.foregroundStyle(Design.Palette.accent) : text
    }

    // MARK: 目录树平铺

    private struct DirectoryEntry {
        let node: WikiTree.Node
        let depth: Int
        /// 所属一级目录的标识色（子孙继承并压淡）
        let tint: Color
    }

    private var expandedDirectories: Set<String> {
        Set(expandedDirectoriesRaw.split(separator: "\n").map(String.init))
    }

    private func storeExpanded(_ paths: Set<String>) {
        expandedDirectoriesRaw = paths.sorted().joined(separator: "\n")
    }

    /// 前序遍历把树压平成可见行；没展开的节点，子孙不出现。
    /// 标识色按一级目录在树中的次序取：树的次序固定，颜色就稳定（目录增删会顺移）。
    private var visibleDirectories: [DirectoryEntry] {
        var result: [DirectoryEntry] = []
        let expanded = expandedDirectories
        func walk(_ node: WikiTree.Node, depth: Int, rootTint: Color) {
            let tint = depth == 0 ? rootTint : rootTint.opacity(Design.Metrics.directoryChildTintOpacity)
            result.append(DirectoryEntry(node: node, depth: depth, tint: tint))
            if expanded.contains(node.path) {
                for child in node.children {
                    walk(child, depth: depth + 1, rootTint: rootTint)
                }
            }
        }
        // 「微信文章」不在树里列（入口在顶部一排，与来源目录同级）；标识色按列出来的次序取
        let shown = library.tree.filter { $0.path != CaptureRouting.weixinArticleDirectory }
        for (index, node) in shown.enumerated() {
            walk(node, depth: 0, rootTint: Design.Palette.directoryTint(index))
        }
        return result
    }

    private func toggleDirectory(_ path: String) {
        let expanded = expandedDirectories
        storeExpanded(expanded.contains(path) ? expanded.subtracting([path]) : expanded.union([path]))
    }

    /// 选中的目录藏在没展开的上级里时（面包屑点进去、启动时恢复的范围），把各级上级展开，选中行才看得见
    private func revealAncestors(of scope: WikiQuery.Scope) {
        guard case let .directory(path) = scope else { return }
        let components = path.split(separator: "/").map(String.init)
        guard components.count > 1 else { return }
        let ancestors = (1 ..< components.count).map { components[..<$0].joined(separator: "/") }
        let expanded = expandedDirectories
        let merged = expanded.union(ancestors)
        if merged != expanded {
            storeExpanded(merged)
        }
    }

    private func failureDetail() -> String {
        let shown = library.failures.prefix(10)
        var lines = shown.map { "\($0.path) — \($0.reason)" }
        let rest = library.failures.count - shown.count
        if rest > 0 {
            lines.append("…另 \(rest) 条")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - 目录行（缩进表层级；折叠箭头只在悬停时于右侧浮现——骨架在 SidebarTreeRow，这里只给内容与无障碍）

private struct DirectoryRow: View {
    let node: WikiTree.Node
    let depth: Int
    let tint: Color
    let isExpanded: Bool
    let toggle: () -> Void

    private var hasChildren: Bool {
        !node.children.isEmpty
    }

    var body: some View {
        SidebarTreeRow(
            depth: depth,
            count: node.count,
            name: node.name,
            isExpanded: isExpanded,
            hasChildren: hasChildren,
            toggle: toggle
        ) {
            // 方向 3：目录用一道标识色竖条，不用描边文件夹图标（颜色读得更清楚、更安静）
            SidebarRowLabel(title: node.name, symbol: "folder", tint: tint, bar: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.name)，\(node.count) 条")
        .accessibilityValue(hasChildren ? (isExpanded ? "已展开" : "已折叠") : "")
        .accessibilityAction(named: isExpanded ? "折叠" : "展开", toggle)
        .accessibilityIdentifier("wiki-dir-\(node.path)")
    }
}

// MARK: - 侧栏行内容（图标尺寸 / 图文间距由令牌决定；入口行与目录行各自上色，其余随系统强调色；设置窗口侧栏共用）

struct SidebarRowLabel: View {
    let title: String
    let symbol: String
    var tint: Color?
    /// 目录行：图标位换成标识色竖条（方向 3，2026-11-26）
    var bar = false

    var body: some View {
        HStack(spacing: Design.Metrics.sidebarIconGap) {
            Group {
                if bar {
                    RoundedRectangle(cornerRadius: Design.Metrics.sidebarTintBarWidth / 2, style: .continuous)
                        .fill(tint ?? Design.Palette.inkTertiary)
                        .frame(width: Design.Metrics.sidebarTintBarWidth, height: Design.Metrics.sidebarTintBarHeight)
                        .accessibilityHidden(true)
                } else {
                    icon
                        .font(.system(size: Design.Metrics.sidebarIconSize, weight: .medium))
                }
            }
            .frame(width: Design.Metrics.sidebarIconWidth)
            Text(title)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var icon: some View {
        if let tint {
            Image(systemName: symbol).foregroundStyle(tint)
        } else {
            Image(systemName: symbol).foregroundStyle(Design.Palette.accent)
        }
    }
}

// MARK: - 来源目录入口的图标与颜色

private extension SourceSection {
    /// 图标：B 站是电视、Dia 是浏览器、GitHub 是代码（`</>`)——SF Symbol 里没有三家的品牌标记，取语义最近的。
    /// GitHub 不用 star：星形留给库自己的「星标」那一行
    nonisolated var symbol: String {
        switch self {
        case .bilibili: "tv"
        case .dia: "globe"
        case .github: "chevron.left.forwardslash.chevron.right"
        }
    }

    nonisolated var tint: Color {
        switch self {
        case .bilibili: Design.Palette.scopeBilibili
        case .dia: Design.Palette.scopeDia
        case .github: Design.Palette.scopeGitHub
        }
    }
}
