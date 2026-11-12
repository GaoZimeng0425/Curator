import AppKit
import SwiftUI

// MARK: - 侧栏（目录主导 · 44pt 行 · 1px guide 树）

//
// 分组标题是句式二级标题（14pt / 600），不做大写宽距 micro 字母装饰。
// 所有行都是 full-width 可点（D1）：整行铺 hover / 选中色，内容居左，计数右对齐且留位。
// 目录树保留 V2：1px 竖 guide 线 + 点行折叠，无 chevron glyph；子级每层缩进 12pt。

struct WikiSidebarView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density

    @State private var showFailures = false
    @State private var showTags = false
    @State private var showPendingConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScopeRow(
                    symbol: "tray.full",
                    tint: Design.Palette.inkTertiary,
                    title: "全部",
                    count: library.totalCount,
                    scope: .all,
                    accessibilityID: "wiki-scope-全部"
                )
                ScopeRow(
                    symbol: "star",
                    tint: Design.Palette.star,
                    title: "星标",
                    count: library.starredCount,
                    scope: .starred,
                    accessibilityID: "wiki-scope-星标"
                )
                ScopeRow(
                    symbol: "tray.and.arrow.down",
                    tint: library.inboxCount > 0 ? Design.Palette.accent : Design.Palette.inkTertiary,
                    title: "待整理",
                    count: library.inboxCount,
                    scope: .inbox,
                    badge: library.inboxCount > 0,
                    accessibilityID: "wiki-scope-待整理"
                )
                if !library.pendingProposals.isEmpty {
                    PendingRow(count: library.pendingProposals.count) {
                        showPendingConfirm = true
                    }
                }

                SidebarSectionHeader("目录")

                if library.tree.isEmpty {
                    Text("让 agent 整理「待整理」后，目录会出现在这里")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Design.Metrics.sidebarChildIndent)
                        .padding(.vertical, Design.Spacing.sm)
                } else {
                    ForEach(library.tree) { node in
                        DirectoryNodeRow(node: node, depth: 0)
                    }
                }

                if !library.failures.isEmpty {
                    FailureRow(count: library.failures.count) { showFailures = true }
                }

                SidebarSectionHeader(
                    "标签",
                    isExpanded: showTags,
                    action: { showTags.toggle() }
                )

                if showTags {
                    ForEach(library.topTags, id: \.tag) { entry in
                        TagRow(entry: entry)
                    }
                }
            }
            .padding(.horizontal, density.sidebarHorizontalPadding)
            .padding(.vertical, Design.Spacing.lg)
        }
        // 侧栏底：NSVisualEffectView 直控——比系统默认 sidebar 材质更透一档
        // （underWindowBackground + behindWindow，桌面壁纸明显透入）
        .background(SidebarVibrancyBackground())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Design.Palette.hairline)
                .frame(width: Design.Metrics.hairlineWidth)
        }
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

// MARK: - 分组标题（micro 标签：与可点行差整一档——11pt 三级灰、无铺色；组间 24pt）

private struct SidebarSectionHeader: View {
    @Environment(\.designDensity) private var density
    @State private var hovering = false

    let title: String
    var isFirst = false
    var isExpanded: Bool?
    var action: (() -> Void)?

    init(_ title: String, isFirst: Bool = false, isExpanded: Bool? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.isFirst = isFirst
        self.isExpanded = isExpanded
        self.action = action
    }

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    content
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .accessibilityLabel(title)
                .accessibilityIdentifier("wiki-section-\(title)")
            } else {
                content
            }
        }
        .padding(.top, isFirst ? 0 : density.sidebarSectionGap)
    }

    private var content: some View {
        HStack(spacing: Design.Spacing.sm) {
            Text(title)
                .font(Design.Font.micro)
                .foregroundStyle(Design.Palette.inkTertiary)
            Spacer(minLength: 0)
            if let isExpanded {
                // 可折叠组的交互暗示只留给 chevron：hover 变亮、不铺整行色
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: Design.Metrics.chevronSize, weight: .semibold))
                    .foregroundStyle(hovering ? Design.Palette.inkSecondary : Design.Palette.inkTertiary)
            }
        }
        .padding(.horizontal, Design.Metrics.sidebarChildIndent)
        .frame(height: Design.Metrics.sectionHeaderHeight)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle()) // 可折叠组整行仍是点击目标，只是外观不铺色
    }
}

// MARK: - 资料库入口行（全行铺色；计数右对齐留位）

private struct ScopeRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
    @Environment(\.controlActiveState) private var activeState
    @State private var hovering = false

    let symbol: String
    let tint: SwiftUI.Color
    let title: String
    let count: Int
    let scope: WikiQuery.Scope
    var badge = false
    let accessibilityID: String

    private var selected: Bool {
        library.scope == scope
    }

    var body: some View {
        Button {
            library.scope = scope
        } label: {
            HStack(spacing: Design.Spacing.sm) {
                Image(systemName: symbol)
                    .font(.system(size: Design.Metrics.sidebarIconSize))
                    .foregroundStyle(selected ? Design.Palette.accent : tint)
                    .frame(width: Design.Metrics.sidebarIconWidth)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(title)
                        .font(Design.Font.sidebarRow)
                        .foregroundStyle(selected ? Design.Palette.ink : Design.Palette.inkSecondary)
                        .lineLimit(1)
                    Spacer(minLength: Design.Spacing.sm)
                    SidebarCount(count: count, badge: badge, selected: selected)
                }
            }
            .padding(.leading, Design.Metrics.sidebarChildIndent)
            .padding(.trailing, Design.Spacing.sm)
            .frame(height: density.sidebarRowMinHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background(rowBackground(hovering: hovering, selected: selected, active: activeState != .inactive))
        .accessibilityLabel("\(title)，\(count) 条")
        .accessibilityValue(selected ? "已选中" : "")
        .accessibilityIdentifier(accessibilityID)
    }
}

// MARK: - 待确认行（琥珀角标；点击打开确认清单）

private struct PendingRow: View {
    @Environment(\.designDensity) private var density
    @Environment(\.controlActiveState) private var activeState
    @State private var hovering = false

    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Design.Spacing.sm) {
                Image(systemName: "questionmark.bubble")
                    .font(.system(size: Design.Metrics.sidebarIconSize))
                    .foregroundStyle(Design.Palette.accent)
                    .frame(width: Design.Metrics.sidebarIconWidth)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("待确认")
                        .font(Design.Font.sidebarRow)
                        .foregroundStyle(Design.Palette.ink)
                        .lineLimit(1)
                    Spacer(minLength: Design.Spacing.sm)
                    SidebarCount(count: count, badge: true, selected: false)
                }
            }
            .padding(.leading, Design.Metrics.sidebarChildIndent)
            .padding(.trailing, Design.Spacing.sm)
            .frame(height: density.sidebarRowMinHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background(rowBackground(hovering: hovering, selected: false, active: activeState != .inactive))
        .accessibilityLabel("待确认，\(count) 条")
        .accessibilityIdentifier("wiki-scope-待确认")
    }
}

// MARK: - 标签行（紧凑；真实计数）

private struct TagRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
    @Environment(\.controlActiveState) private var activeState
    @State private var hovering = false

    let entry: (tag: String, count: Int)

    private var selected: Bool {
        library.scope == .tag(entry.tag)
    }

    var body: some View {
        Button {
            library.scope = .tag(entry.tag)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("#\(entry.tag)")
                    .font(Design.Font.sidebarRow)
                    .foregroundStyle(selected ? Design.Palette.ink : Design.Palette.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: Design.Spacing.sm)
                SidebarCount(count: entry.count, badge: false, selected: selected)
            }
            .padding(.leading, Design.Metrics.sidebarChildIndent)
            .padding(.trailing, Design.Spacing.sm)
            .frame(height: density.sidebarRowMinHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background(rowBackground(hovering: hovering, selected: selected, active: activeState != .inactive))
        .accessibilityLabel("#\(entry.tag)，\(entry.count) 条")
        .accessibilityValue(selected ? "已选中" : "")
        .accessibilityIdentifier("wiki-scope-tag-\(entry.tag)")
    }
}

// MARK: - 目录节点（V2 guide 线 + 点行折叠）

private struct DirectoryNodeRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
    @Environment(\.controlActiveState) private var activeState
    @State private var expanded = true
    @State private var hovering = false

    let node: WikiTree.Node
    let depth: Int

    private var selected: Bool {
        library.scope == .directory(node.path)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row
            if expanded, !node.children.isEmpty {
                children
            }
        }
    }

    private var row: some View {
        Button {
            library.scope = .directory(node.path)
            if !node.children.isEmpty {
                expanded.toggle()
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(node.name)
                    .font(Design.Font.sidebarRow)
                    .foregroundStyle(selected ? Design.Palette.ink : Design.Palette.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: Design.Spacing.sm)
                SidebarCount(count: node.count, badge: false, selected: selected)
            }
            .padding(.leading, CGFloat(depth) * Design.Metrics.treeIndentStep + Design.Metrics.sidebarChildIndent)
            .padding(.trailing, Design.Spacing.sm)
            .frame(height: density.sidebarRowMinHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background(rowBackground(hovering: hovering, selected: selected, active: activeState != .inactive))
        .accessibilityLabel("\(node.name)，\(node.count) 条")
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("wiki-dir-\(node.path)")
    }

    private var children: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(node.children) { child in
                DirectoryNodeRow(node: child, depth: depth + 1)
            }
        }
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Design.Palette.guide)
                .frame(width: Design.Metrics.hairlineWidth)
                .padding(.vertical, Design.Metrics.treeGuideTopPadding)
                .offset(x: CGFloat(depth) * Design.Metrics.treeIndentStep
                    + Design.Metrics.sidebarChildIndent
                    + Design.Metrics.treeGuideOffset)
                .allowsHitTesting(false)
        }
    }

    private var accessibilityValue: String {
        if node.children.isEmpty {
            return selected ? "已选中" : ""
        }
        if selected {
            return expanded ? "已展开，已选中" : "已折叠，已选中"
        }
        return expanded ? "已展开" : "已折叠"
    }
}

// MARK: - 解析失败入口（深红描边 + 深红底浅色文案）

private struct FailureRow: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Design.Spacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: Design.Metrics.rowIconSize))
                    .foregroundStyle(Design.Palette.danger)
                Text("\(count) 个文件无法解析")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.errorText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Design.Spacing.md)
            .frame(height: Design.Metrics.buttonHeight)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                    .fill(Design.Palette.errorBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                    .stroke(Design.Palette.errorBorder, lineWidth: Design.Metrics.hairlineWidth)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, Design.Spacing.lg)
        .accessibilityLabel("\(count) 个文件无法解析，查看详情")
        .accessibilityIdentifier("wiki-parse-failures")
    }
}

// MARK: - 计数 / 角标（0 灰显但留位）

private struct SidebarCount: View {
    let count: Int
    let badge: Bool
    let selected: Bool

    var body: some View {
        if badge, count > 0 {
            Text("\(count)")
                .font(Design.Font.sidebarCount.weight(.semibold))
                .foregroundStyle(Design.Palette.accentInk)
                .padding(.horizontal, Design.Metrics.badgeHorizontalPadding)
                .frame(minWidth: Design.Metrics.badgeMinWidth, minHeight: Design.Metrics.badgeHeight)
                .background(Design.Palette.accent, in: Capsule())
        } else {
            Text("\(count)")
                .font(Design.Font.sidebarCount)
                .foregroundStyle(countColor)
                .frame(minWidth: Design.Metrics.countMinWidth, alignment: .trailing)
        }
    }

    private var countColor: SwiftUI.Color {
        if count == 0 {
            return Design.Palette.inkTertiary.opacity(Design.Metrics.zeroCountOpacity)
        }
        return selected ? Design.Palette.accent : Design.Palette.inkTertiary
    }
}

// MARK: - 共用行背景（整行铺色；窗口失焦时选中退成系统未强调灰、hover 消隐）

private func rowBackground(hovering: Bool, selected: Bool, active: Bool = true) -> some View {
    RoundedRectangle(cornerRadius: Design.Radius.row, style: .continuous)
        .fill(
            selected
                ? (active ? Design.Palette.selection : Design.Palette.selectionInactive)
                : (hovering && active ? Design.Palette.hover : .clear)
        )
}

// MARK: - 侧栏透明底（NSVisualEffectView 包装）

/// 系统 sidebar 材质偏含蓄；这里直控材质取更透的 `underWindowBackground`
/// + behind-window 混合 + 强制 active（窗口失焦也不褪成灰板）。
private struct SidebarVibrancyBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
    }
}
