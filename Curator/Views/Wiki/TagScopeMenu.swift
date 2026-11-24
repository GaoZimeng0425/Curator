import SwiftUI

// MARK: - 中栏工具栏段（左缘两行标题：范围名·时间分节 · 右缘标签筛选）

//
// 2026-11-23：工具栏按 split view 分栏分段——系统在栏边界放跟踪分隔线，中栏可以有自己的左右两簇。
// 此前「macOS 工具栏只有左/中/右三坑位、对不齐分栏」的结论是错的（当时只往详情栏挂过条目）。
// 配方在本机实测成立（macOS 27.2，窗口 1280，中栏 204…573）：
//   .navigation  → 中栏左缘（212…）；ToolbarSpacer(.flexible) 把下一项推到栏内右缘；
//   .primaryAction → 中栏右缘（…564 = 栏边界 − 9）；根上 .toolbar(removing: .title) 腾出这一格。
// 注意：.navigation 不分栏——任何一栏声明的 .navigation 都排进同一左簇（折叠钮之后）。
// macOS 15 没有弹性 ToolbarSpacer：退回菜单紧挨范围名（15 上未实测）。

/// 中栏左缘的标题块（两行，邮件「收件箱 / 67 未读」同款）：范围名 ＋ 当前所在的时间分节。
/// 分节名原先在工具栏下方单独一条 safeAreaBar 里（左缘 16.5pt，标题 7.5pt，卡片 20.5pt，三者不齐），
/// 2026-11-23 用户嫌间距不统一，并入标题第二行；标题块左缘对齐到卡片左缘。
struct ScopeTitleLabel: View {
    @Environment(WikiLibrary.self) private var library
    /// 第二行：当前所在时间分节；nil = 没有条目（行位保留，标题不上下跳）
    let band: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.xs / 2) {
            Text(library.scope.title)
                .font(Design.Font.toolbarTitle)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityAddTraits(.isHeader)
            Text(band ?? " ")
                .font(Design.Font.toolbarSubtitle)
                .foregroundStyle(Design.Palette.inkSecondary)
                .lineLimit(1)
                .accessibilityHidden(band == nil)
        }
        // 中栏最窄 300pt：范围名与标签菜单的封顶宽度之和必须留得下（见 tagMenuMaxWidth）
        .frame(maxWidth: Design.Metrics.scopeTitleMaxWidth, alignment: .leading)
        .modifier(AlignScopeTitleToCardEdge())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("wiki-scope-title")
    }
}

/// 标题块左缘对齐到卡片左缘（内缩量见 Design.Metrics.scopeTitleLeadingInset，随卡片内缩推导；
/// 在 macOS 26+ 实测，更早系统不补偿）
private struct AlignScopeTitleToCardEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.padding(.leading, Design.Metrics.scopeTitleLeadingInset)
        } else {
            content
        }
    }
}

/// 标签筛选菜单：与侧栏「标签」分组同一语义（标签是范围，不是叠加在目录上的过滤）。
/// 选中项走系统菜单勾选列（Toggle 映射成 NSMenuItem 状态），非标签、非全部的范围不勾任何一项。
struct TagScopeMenu: View {
    @Environment(WikiLibrary.self) private var library

    private var activeTag: String? {
        if case let .tag(tag) = library.scope {
            tag
        } else {
            nil
        }
    }

    var body: some View {
        // 库里有一百多个标签，全列出来菜单太长（2026-11-24 用户）：直接列高频的前几个（与侧栏「标签」分组同一批），
        // 其余收进「更多标签」子菜单。两个来源同一排序（次数降序、同数按名），所以是同一张表的前后两段。
        let shown = library.topTags
        let rest = library.allTagCounts.dropFirst(shown.count)
        return Menu {
            scopeToggle("全部", count: nil, isOn: library.scope == .all) {
                library.scope = .all
            }
            Divider()
            ForEach(shown, id: \.tag) { entry in
                tagToggle(entry)
            }
            if !rest.isEmpty {
                Divider()
                Menu("更多标签（\(rest.count)）") {
                    ForEach(Array(rest), id: \.tag) { entry in
                        tagToggle(entry)
                    }
                }
            }
        } label: {
            Label(activeTag.map { "#\($0)" } ?? "标签", systemImage: "tag")
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: Design.Metrics.tagMenuMaxWidth)
        }
        .help("按标签筛选")
        .accessibilityIdentifier("wiki-tag-menu")
    }

    /// 单选用 Toggle 呈现：取消勾选（点已选中的项）不改变范围
    private func scopeToggle(_ title: String, count: Int?, isOn: Bool, onSelect: @escaping () -> Void) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: {
            if $0 {
                onSelect()
            }
        })) {
            // 菜单项只认纯文本：计数并进标题，不做尾部对齐
            Text(count.map { "\(title)  \($0)" } ?? title)
        }
    }

    private func tagToggle(_ entry: (tag: String, count: Int)) -> some View {
        scopeToggle("#\(entry.tag)", count: entry.count, isOn: library.scope == .tag(entry.tag)) {
            library.scope = .tag(entry.tag)
        }
    }
}
