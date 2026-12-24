import AppKit
import SwiftUI

// MARK: - 聚集点浮层详情（目录 / 主题标签 / 盲区聚集点，680pt 浮层内）

struct GraphClusterDetailView: View {
    @Environment(WikiLibrary.self) private var library

    let node: WikiGraphNode
    let audit: WikiAuditReport
    let onSelectItem: (String) -> Void
    let onToggleExpand: (() -> Void)?
    let onClose: () -> Void

    @State private var copiedPrompt = false
    @State private var copyTask: Task<Void, Never>?

    private var members: [WikiItem] {
        switch node.kind {
        case let .directory(path, _):
            library.items.filter { WikiQuery.directoryMatches($0.path, directory: path) }
        case let .tag(name), let .gap(name):
            library.items.filter { $0.tags.contains(name) }
        case .wiki, .item:
            []
        }
    }

    private var gapCluster: WikiAuditReport.GapCluster? {
        guard case let .gap(tag) = node.kind else { return nil }
        return audit.gapClusters.first { $0.tag == tag }
    }

    private var directoryShares: [WikiAuditReport.DirectoryShare] {
        if let gapCluster {
            return gapCluster.directoryBreakdown
        }
        var counts: [String: Int] = [:]
        for item in members {
            let key = WikiGraph.topDirectory(of: item.path) ?? "待整理"
            counts[key, default: 0] += 1
        }
        return counts.sorted { $0.value > $1.value }
            .map { WikiAuditReport.DirectoryShare(directory: $0.key, count: $0.value) }
    }

    private var tintMap: [String: Int] {
        WikiGraph.directoryTintMap(tree: library.tree)
    }

    private var kindCaption: String {
        switch node.kind {
        case .directory: "目录集群"
        case .tag: "跨目录主题标签"
        case .gap: "待写综述盲区"
        case .wiki: "Wiki 页"
        case .item: "条目"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.Spacing.lg) {
                header
                if let gapCluster {
                    gapPromptCard(gapCluster)
                }
                if directoryShares.count > 1 {
                    distributionSection
                }
                Divider()
                itemsSection
            }
            .padding(.horizontal, Design.Spacing.xl)
            .padding(.vertical, Design.Spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("wiki-graph-cluster-detail")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            HStack(alignment: .center, spacing: Design.Spacing.sm) {
                Text(kindCaption)
                    .font(Design.Font.detailMeta)
                    .foregroundStyle(Design.Palette.inkTertiary)
                Spacer()
                if let onToggleExpand {
                    Design.GlassButton(node.isExpanded ? "画布收起" : "画布展开") {
                        onToggleExpand()
                    }
                }
                openInLibraryButton
                Design.GlassButton("关闭") { onClose() }
            }
            Text(node.title)
                .font(Design.Font.detailTitle)
                .foregroundStyle(Design.Palette.ink)
                .lineLimit(2)
            Text(node.subtitle)
                .font(Design.Font.body)
                .foregroundStyle(Design.Palette.inkSecondary)
        }
    }

    @ViewBuilder
    private var openInLibraryButton: some View {
        switch node.kind {
        case let .directory(path, _):
            Design.GlassButton("进目录查看") {
                library.scope = .directory(path)
            }
        case let .tag(name), let .gap(name):
            Design.GlassButton("按标签查看") {
                library.scope = .tag(name)
            }
        default:
            EmptyView()
        }
    }

    private func gapPromptCard(_ cluster: WikiAuditReport.GapCluster) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            Text("该主题已横跨 \(cluster.directoryCount) 个目录、共 \(cluster.itemCount) 条藏品，尚未形成 Wiki 综述。")
                .font(Design.Font.body)
                .foregroundStyle(Design.Palette.inkSecondary)
            HStack(spacing: Design.Spacing.sm) {
                Design.GlassButton(copiedPrompt ? "✓ 已复制整理提示" : "复制给 agent 的整理提示", prominent: true) {
                    copyPrompt(for: cluster)
                }
                .accessibilityIdentifier("wiki-graph-copy-gap-prompt")
                if cluster.coveredByWikiCount > 0 {
                    Text("已有 Wiki 覆盖 \(cluster.coveredByWikiCount) 条")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                }
            }
        }
        .padding(Design.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Design.Palette.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                .stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth)
        )
    }

    private var distributionSection: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            Text("跨目录分布")
                .font(Design.Font.caption.weight(.semibold))
                .foregroundStyle(Design.Palette.inkTertiary)
            let total = max(members.count, 1)
            ForEach(directoryShares.prefix(6), id: \.directory) { share in
                let tint = tintMap[share.directory].map(Design.Palette.directoryTint) ?? Design.Palette.inkTertiary
                HStack(spacing: Design.Spacing.sm) {
                    Circle()
                        .fill(tint)
                        .frame(width: 7, height: 7)
                    Text(share.directory)
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.ink)
                        .frame(width: 96, alignment: .leading)
                        .lineLimit(1)
                    GeometryReader { proxy in
                        let fraction = CGFloat(share.count) / CGFloat(total)
                        RoundedRectangle(cornerRadius: Design.Metrics.graphClusterBarRadius)
                            .fill(tint.opacity(0.55))
                            .frame(width: max(proxy.size.width * fraction, 4), height: Design.Metrics.graphClusterBarHeight)
                            .frame(maxHeight: .infinity, alignment: .center)
                    }
                    .frame(height: 14)
                    Text("\(share.count)")
                        .font(Design.Font.metaMono)
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .frame(width: 32, alignment: .trailing)
                }
            }
        }
    }

    private var itemsSection: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            Text("包含条目（\(members.count)）")
                .font(Design.Font.caption.weight(.semibold))
                .foregroundStyle(Design.Palette.inkTertiary)
            LazyVStack(spacing: 0) {
                ForEach(members.prefix(60)) { item in
                    Button {
                        onSelectItem(item.id)
                    } label: {
                        clusterItemRow(item)
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Design.Palette.hairline)
                }
            }
            if members.count > 60 {
                Text("仅列出前 60 条；点右上角可进列表看全部。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .padding(.top, Design.Spacing.xs)
            }
        }
    }

    private func clusterItemRow(_ item: WikiItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Design.Spacing.xs) {
                    Text(item.title)
                        .font(Design.Font.cardTitle)
                        .foregroundStyle(Design.Palette.ink)
                        .lineLimit(1)
                    if item.starred {
                        Image(systemName: "star.fill")
                            .font(Design.Font.star)
                            .foregroundStyle(Design.Palette.star)
                    }
                }
                if let desc = item.description, !desc.isEmpty {
                    Text(desc)
                        .font(Design.Font.cardSummary)
                        .foregroundStyle(Design.Palette.inkSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Design.Spacing.sm)
            Text(item.directoryLabel)
                .font(Design.Font.detailMeta)
                .foregroundStyle(Design.Palette.inkTertiary)
                .lineLimit(1)
        }
        .padding(.vertical, Design.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func copyPrompt(for cluster: WikiAuditReport.GapCluster) {
        let itemsByID = Dictionary(uniqueKeysWithValues: library.items.map { ($0.id, $0) })
        let prompt = audit.agentPrompt(for: cluster, itemsByID: itemsByID)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(prompt, forType: .string)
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

private extension WikiItem {
    var directoryLabel: String {
        let dir = (path as NSString).deletingLastPathComponent
        if dir == "_inbox" {
            return "待整理"
        }
        return dir == "." ? "根目录" : dir
    }
}
