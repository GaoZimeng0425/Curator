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
    /// 折叠的目录路径；默认全部展开（与旧侧栏一致），刷新时节点按 path 认领状态
    @State private var collapsedDirectories: Set<String> = []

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
        // 底=系统 sidebar 材质（NavigationSplitView 自带）：工具栏与滚动区同一种材质，随窗口焦点变灰
        .sheet(isPresented: $showPendingConfirm) {
            PendingConfirmSheet()
        }
        .alert("无法解析的文件", isPresented: $showFailures) {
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
            ForEach(visibleDirectories, id: \.node.path) { entry in
                DirectoryRow(
                    node: entry.node,
                    depth: entry.depth,
                    isExpanded: !collapsedDirectories.contains(entry.node.path),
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
                title: "\(count) 个文件无法解析",
                symbol: "exclamationmark.triangle.fill",
                tint: Design.Palette.danger
            )
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(count) 个文件无法解析，查看详情")
        .accessibilityIdentifier("wiki-parse-failures")
    }

    /// 只有需要处理的计数（待整理 / 待确认）染强调色；0 返回 nil 让系统隐藏角标。
    private func badgeText(_ count: Int, highlighted: Bool) -> Text? {
        guard count > 0 else { return nil }
        let text = Text("\(count)")
        return highlighted ? text.foregroundStyle(.tint) : text
    }

    // MARK: 目录树平铺

    private struct DirectoryEntry {
        let node: WikiTree.Node
        let depth: Int
    }

    /// 前序遍历把树压平成可见行；折叠节点的子孙不出现。
    private var visibleDirectories: [DirectoryEntry] {
        var result: [DirectoryEntry] = []
        func walk(_ nodes: [WikiTree.Node], depth: Int) {
            for node in nodes {
                result.append(DirectoryEntry(node: node, depth: depth))
                if !collapsedDirectories.contains(node.path) {
                    walk(node.children, depth: depth + 1)
                }
            }
        }
        walk(library.tree, depth: 0)
        return result
    }

    private func toggleDirectory(_ path: String) {
        if collapsedDirectories.contains(path) {
            collapsedDirectories = collapsedDirectories.subtracting([path])
        } else {
            collapsedDirectories = collapsedDirectories.union([path])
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

// MARK: - 目录行（缩进表层级；折叠箭头只在悬停时于右侧浮现）

private struct DirectoryRow: View {
    @State private var hovering = false

    let node: WikiTree.Node
    let depth: Int
    let isExpanded: Bool
    let toggle: () -> Void

    private var hasChildren: Bool {
        !node.children.isEmpty
    }

    var body: some View {
        HStack(spacing: 0) {
            SidebarRowLabel(title: node.name, symbol: "folder")
                .padding(.leading, CGFloat(depth) * Design.Metrics.treeIndentStep)
            Spacer(minLength: Design.Spacing.xs)
            if hasChildren {
                // 位置常驻、可见性随悬停：箭头出现时行内容不跳动
                Button(action: toggle) {
                    SidebarChevron(isExpanded: isExpanded)
                }
                .buttonStyle(.borderless)
                .opacity(hovering ? 1 : 0)
                .allowsHitTesting(hovering)
                .accessibilityLabel(isExpanded ? "折叠 \(node.name)" : "展开 \(node.name)")
            }
        }
        .badge(node.count)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.name)，\(node.count) 条")
        .accessibilityValue(hasChildren ? (isExpanded ? "已展开" : "已折叠") : "")
        .accessibilityAction(named: isExpanded ? "折叠" : "展开", toggle)
        .accessibilityIdentifier("wiki-dir-\(node.path)")
    }
}

// MARK: - 侧栏行内容（图标尺寸 / 图文间距由令牌决定；入口行各自上色，其余随系统强调色；设置窗口侧栏共用）

struct SidebarRowLabel: View {
    let title: String
    let symbol: String
    var tint: Color?

    var body: some View {
        HStack(spacing: Design.Metrics.sidebarIconGap) {
            icon
                .font(.system(size: Design.Metrics.sidebarIconSize, weight: .medium))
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
            Image(systemName: symbol).foregroundStyle(.tint)
        }
    }
}

// MARK: - 分组标题（系统分组标题字号、次级灰加粗；悬停时右侧浮现折叠箭头，整行可点）

private struct SidebarSectionHeader: View {
    @State private var hovering = false

    let title: String
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            isExpanded.toggle()
        } label: {
            HStack(spacing: 0) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: Design.Spacing.xs)
                SidebarChevron(isExpanded: isExpanded)
                    .opacity(hovering ? 1 : 0)
            }
            // 右缘让出滚动条宽度（DESIGN.md「滚动条永远留位」）：叠加式滚动条浮现时不压住箭头
            .padding(.trailing, Design.Metrics.scrollerGutter)
            .padding(.bottom, Design.Metrics.sidebarHeaderBottomGap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(isExpanded ? "已展开" : "已折叠")
        .accessibilityIdentifier("wiki-section-\(title)")
    }
}

// MARK: - 折叠箭头（分组标题与目录行共用同一尺寸，比正文小一档）

private struct SidebarChevron: View {
    let isExpanded: Bool

    var body: some View {
        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
            .font(.system(size: Design.Metrics.chevronSize, weight: .semibold))
            .foregroundStyle(.tertiary)
            .frame(width: Design.Metrics.chevronHitSize, height: Design.Metrics.chevronHitSize)
            .contentShape(Rectangle())
    }
}
