import SwiftUI

// MARK: - 侧栏（B 精密暗色 · 目录主导 · 自绘行，不走 List）

//
// 每一条按钮都是固定高度 + 统一 padding + 统一选中语法：全行 selBG 铺色 + 琥珀图标/计数。
// 目录树 = 子行缩进（资料库子级 +12，逐级 +12，无划线）+ 点行折叠/过滤（无 chevron glyph）。
// 标签折叠成底部一行，目录树占侧栏主体。

struct WikiSidebarView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
    @State private var showFailures = false
    @State private var showTags = false
    @State private var showPendingConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                SectionLabel("资料库", isFirst: true)

                ScopeRow(symbol: "tray.full", tint: .secondary, title: "全部",
                         count: library.totalCount, scope: .all,
                         accessibilityID: "wiki-scope-全部")
                ScopeRow(symbol: "star.fill", tint: Design.Palette.star, title: "星标",
                         count: library.starredCount, scope: .starred,
                         accessibilityID: "wiki-scope-星标")
                ScopeRow(symbol: "tray.and.arrow.down.fill",
                         tint: library.inboxCount > 0 ? Design.Palette.accent : .secondary,
                         title: "待整理", count: library.inboxCount, scope: .inbox,
                         badge: library.inboxCount > 0,
                         accessibilityID: "wiki-scope-待整理")
                if !library.pendingProposals.isEmpty {
                    PendingRow(
                        count: library.pendingProposals.count,
                        accessibilityID: "wiki-scope-待确认"
                    ) { showPendingConfirm = true }
                        .sheet(isPresented: $showPendingConfirm) { PendingConfirmSheet() }
                }

                SectionLabel("目录")

                let tree = library.tree
                if tree.isEmpty {
                    Text("让 agent 整理「待整理」即出现分层")
                        .font(.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                } else {
                    ForEach(tree) { node in
                        DirectoryNodeRow(node: node, depth: 0)
                    }
                }

                if !library.failures.isEmpty {
                    Button {
                        showFailures = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.system(size: 12))
                            Text("\(library.failures.count) 个文件无法解析")
                                .font(.caption)
                            Spacer()
                        }
                        .foregroundStyle(.orange)
                        .padding(.leading, Design.Metrics.sidebarChildIndent)
                        .padding(.trailing, 8)
                        .frame(height: density.sidebarRowMinHeight)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("wiki-parse-failures")
                }

                // 标签（折叠一行，目录树占主体）
                tagsSection
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
        }
        .scrollIndicators(.never)
        .background(Design.Palette.sidebar)
        .scrollClipDisabled()
        .alert("无法解析的文件", isPresented: $showFailures) {
            Button("打开资料库目录") { NSWorkspace.shared.open(library.root) }
            Button("好", role: .cancel) {}
        } message: {
            Text(failureDetail())
        }
        .navigationSplitViewColumnWidth(
            min: 172,
            ideal: Design.Metrics.sidebarIdealWidth,
            max: Design.Metrics.sidebarMaxWidth
        )
    }

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Design.Palette.hairline)
                .frame(height: 1)
                .padding(.vertical, 4)
            Button {
                showTags.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "tag")
                        .font(.system(size: 12))
                        .foregroundStyle(Design.Palette.inkSecondary)
                        .frame(width: 17)
                    Text("标签")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Design.Palette.inkSecondary)
                    Spacer()
                    Image(systemName: showTags ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Design.Palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .frame(height: 30)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("wiki-tags-toggle")

            if showTags {
                ForEach(library.topTags, id: \.tag) { entry in
                    TagRow(entry: entry)
                }
            }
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

// MARK: - 常驻入口行（固定高度，全行铺色选中）

private struct ScopeRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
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
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(tint)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 15, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Design.Palette.ink : Design.Palette.inkSecondary)
                    .lineLimit(1)
                Spacer()
                if badge {
                    Text("\(count)")
                        .font(Design.Font.monoCaption.weight(.semibold))
                        .foregroundStyle(Design.Palette.badgeText)
                        .padding(.horizontal, 7)
                        .frame(height: 17)
                        .background(Design.Palette.accent, in: Capsule())
                } else {
                    Text("\(count)")
                        .font(Design.Font.monoCaption)
                        .foregroundStyle(selected ? Design.Palette.accent : Design.Palette.inkTertiary)
                }
            }
            .padding(.leading, Design.Metrics.sidebarChildIndent)
            .padding(.trailing, 10)
            .frame(height: density.sidebarRowMinHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background {
            RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
                .fill(selected ? Design.Palette.selection
                    : hovering ? Design.Palette.hover
                    : .clear)
        }
        .accessibilityIdentifier(accessibilityID)
    }
}

// MARK: - 待确认行（accent 角标；点击打开确认清单）

private struct PendingRow: View {
    @Environment(\.designDensity) private var density
    @State private var hovering = false

    let count: Int
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "questionmark.bubble")
                    .font(.system(size: 12))
                    .foregroundStyle(Design.Palette.accent)
                    .frame(width: 17)
                Text("待确认")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.Palette.ink)
                Spacer()
                Text("\(count)")
                    .font(Design.Font.monoCaption.weight(.semibold))
                    .foregroundStyle(Design.Palette.badgeText)
                    .padding(.horizontal, 7)
                    .frame(height: 17)
                    .background(Design.Palette.accent, in: Capsule())
            }
            .padding(.leading, Design.Metrics.sidebarChildIndent)
            .padding(.trailing, 10)
            .frame(height: density.sidebarRowMinHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background {
            RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
                .fill(hovering ? Design.Palette.hover : .clear)
        }
        .accessibilityIdentifier(accessibilityID)
    }
}

// MARK: - 标签行（紧凑档）

private struct TagRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
    @State private var hovering = false

    let entry: (tag: String, count: Int)

    var body: some View {
        Button {
            library.scope = .tag(entry.tag)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "tag")
                    .font(.system(size: 11))
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .frame(width: 17)
                Text(entry.tag)
                    .font(.caption)
                    .foregroundStyle(library.scope == .tag(entry.tag) ? Design.Palette.ink : Design.Palette.inkSecondary)
                    .lineLimit(1)
                Spacer()
                Text("\(entry.count)")
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            .padding(.leading, Design.Metrics.sidebarChildIndent)
            .padding(.trailing, 8)
            .frame(height: density.sidebarRowMinHeight - 4)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background {
            RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
                .fill(library.scope == .tag(entry.tag) ? Design.Palette.selection
                    : hovering ? Design.Palette.hover
                    : .clear)
        }
        .accessibilityIdentifier("wiki-scope-tag-\(entry.tag)")
    }
}

// MARK: - 分组小标签（mono micro；上方留白）

private struct SectionLabel: View {
    let text: String
    var isFirst = false

    init(_ text: String, isFirst: Bool = false) {
        self.text = text
        self.isFirst = isFirst
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isFirst {
                Rectangle()
                    .fill(Design.Palette.hairline)
                    .frame(height: 1)
                    .padding(.vertical, 4)
            }
            HStack {
                Text(text)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Design.Palette.inkSecondary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .frame(height: 44)
        }
        .padding(.top, isFirst ? 2 : 2)
    }
}

// MARK: - 目录节点（缩进层级 + 全行点击：过滤＋折叠/展开）

private struct DirectoryNodeRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
    @State private var expanded = true
    @State private var hovering = false

    let node: WikiTree.Node
    let depth: Int

    var body: some View {
        if node.children.isEmpty {
            row
        } else {
            VStack(alignment: .leading, spacing: 0) {
                row
                if expanded {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(node.children) { child in
                            DirectoryNodeRow(node: child, depth: depth + 1)
                        }
                    }
                }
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
            HStack(spacing: 8) {
                Text(node.name)
                    .font(.system(size: 15, weight: node.children.isEmpty ? .regular : .semibold))
                    .foregroundStyle(selected ? Design.Palette.ink : Design.Palette.inkSecondary)
                    .lineLimit(1)
                Spacer()
                Text("\(node.count)")
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(selected ? Design.Palette.accent : Design.Palette.inkTertiary)
            }
            .padding(.leading, CGFloat(depth) * Design.Metrics.treeIndentStep + Design.Metrics.sidebarChildIndent)
            .padding(.trailing, 8)
            .frame(height: density.sidebarRowMinHeight)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .background {
            RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
                .fill(selected ? Design.Palette.selection
                    : hovering ? Design.Palette.hover
                    : .clear)
        }
        .accessibilityIdentifier("wiki-dir-\(node.path)")
    }

    private var selected: Bool {
        library.scope == .directory(node.path)
    }
}
