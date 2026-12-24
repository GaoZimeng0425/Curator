import AppKit
import SwiftUI

// MARK: - 图谱 Tab 2 中心挑选 sheet 与 Wiki 巡检浮层头

struct GraphFocusPickerSheet: View {
    @Environment(WikiLibrary.self) private var library
    @State private var query = ""

    let onSelect: (WikiGraphFocus) -> Void
    let onClose: () -> Void

    private var matchingPages: [WikiPage] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(library.pages.prefix(12)) }
        return library.pages.filter {
            $0.title.lowercased().contains(q) || $0.summary.lowercased().contains(q) || $0.slug.lowercased().contains(q)
        }
    }

    private var matchingItems: [WikiItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            return Array(library.items.sorted { ($0.starred ? 1 : 0, $0.created) > ($1.starred ? 1 : 0, $1.created) }.prefix(24))
        }
        return Array(WikiQuery.filtered(library.items, scope: .all, query: q).prefix(30))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            HStack {
                Text("选择探索中心")
                    .font(Design.Font.sheetTitle)
                    .foregroundStyle(Design.Palette.ink)
                Spacer()
                Design.GlassButton("关闭") { onClose() }
            }
            TextField("搜索 Wiki 页或条目标题 / 标签…", text: $query)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !matchingPages.isEmpty {
                        sectionLabel("Wiki 主题页")
                        ForEach(matchingPages) { page in
                            pickerRow(
                                symbol: "book.pages",
                                tint: Design.Palette.accent,
                                title: page.title,
                                subtitle: "引用 \(page.itemRefs.count) 条"
                            ) { onSelect(.wiki(page.slug)) }
                        }
                    }
                    if !matchingItems.isEmpty {
                        sectionLabel("藏品条目")
                        ForEach(matchingItems) { item in
                            pickerRow(
                                symbol: "doc.text",
                                tint: Design.Palette.inkSecondary,
                                title: item.title,
                                subtitle: item.tags.prefix(3).map { "#\($0)" }.joined(separator: " ")
                            ) { onSelect(.item(item.id)) }
                        }
                    }
                }
            }
            .frame(height: Design.Metrics.graphPickerMaxHeight)
        }
        .padding(Design.Spacing.xl)
        .frame(width: Design.Metrics.graphPickerMaxWidth)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(Design.Font.detailMeta.weight(.semibold))
            .foregroundStyle(Design.Palette.inkTertiary)
            .padding(.top, Design.Spacing.sm)
            .padding(.bottom, Design.Spacing.xs)
    }

    private func pickerRow(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Design.Spacing.sm) {
                Image(systemName: symbol)
                    .font(Design.Font.caption)
                    .foregroundStyle(tint)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Design.Font.cardTitle)
                        .foregroundStyle(Design.Palette.ink)
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(Design.Font.detailMeta)
                            .foregroundStyle(Design.Palette.inkTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer()
            }
            .padding(.vertical, Design.Spacing.xs + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 图谱浮层里呈现的 Wiki 页（含巡检待处理横幅 + 复制更新提示按钮）
struct GraphWikiDetailPanel: View {
    @Environment(WikiLibrary.self) private var library
    @State private var copiedPrompt = false
    @State private var copyTask: Task<Void, Never>?

    let page: WikiPage
    let issue: WikiAuditReport.PageIssue?
    let audit: WikiAuditReport
    let onOpenItem: (String) -> Void
    let onOpenWikiPage: (String) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let issue {
                issueBanner(issue)
                Divider()
            }
            // 与库里的条目、来源目录的收藏是同一个详情组件；页头右缘放图谱里的动作
            WikiDetailView(
                wikiPage: page,
                onOpenItem: onOpenItem,
                onOpenWikiPage: onOpenWikiPage,
                actions: {
                    HStack(spacing: Design.Spacing.xs) {
                        if library.graphFocus != .wiki(page.slug) {
                            Design.GlassButton("探索关联") {
                                library.openInGraph(.wiki(page.slug))
                            }
                        }
                        Design.GlassButton("进 Wiki") { library.openPage(slug: page.slug) }
                        Design.GlassButton("关闭") { onClose() }
                    }
                }
            )
            .environment(\.showsCaptureButton, false)
            .environment(\.detailInFloatingPanel, true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func issueBanner(_ issue: WikiAuditReport.PageIssue) -> some View {
        HStack(spacing: Design.Spacing.sm) {
            Image(systemName: "exclamationmark.triangle")
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.danger)
            Text(summaryText(issue))
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: Design.Spacing.sm)
            Design.GlassButton(copiedPrompt ? "✓ 已复制" : "复制更新提示", prominent: true) {
                let itemsByID = Dictionary(uniqueKeysWithValues: library.items.map { ($0.id, $0) })
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(audit.agentPrompt(for: issue, itemsByID: itemsByID), forType: .string)
                copiedPrompt = true
                copyTask?.cancel()
                copyTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled {
                        copiedPrompt = false
                    }
                }
            }
        }
        .padding(.horizontal, Design.Spacing.xl)
        .padding(.vertical, Design.Spacing.md)
    }

    private func summaryText(_ issue: WikiAuditReport.PageIssue) -> String {
        var parts: [String] = []
        if !issue.missingItemIDs.isEmpty {
            parts.append("\(issue.missingItemIDs.count) 处失效条目引用")
        }
        if !issue.missingPageSlugs.isEmpty {
            parts.append("\(issue.missingPageSlugs.count) 处失效页互链")
        }
        if !issue.staleCandidateIDs.isEmpty {
            parts.append("\(issue.staleCandidateIDs.count) 条新进相关条目待补")
        }
        return "巡检提示：" + parts.joined(separator: " · ")
    }
}
