import AppKit
import SwiftUI

// MARK: - 条目列表（三栏 Wiki 中栏 · 2026-11-06 平铺行重写）

//
// 去卡片化：每行满宽、无 raised 底、无描边、无阴影；hover 只改整行 tint，
// 选中整行铺琥珀 16%。行结构是 Grid 两行：header（星标 | 字母徽 | 标题+摘要 | 日期）
// 与 meta-row（跨全部列，左右沿与行内边距对齐）。
// 键盘 ↑↓ 仍走场景层 NSEvent monitor；这里只负责把选中项滚进可视区。

struct WikiListView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.designDensity) private var density
    @FocusState.Binding var searchFocused: Bool

    @State private var pendingDelete: WikiItem?
    @State private var showFailures = false
    @State private var deleteMonitor: Any?
    /// 鼠标点选置位：跳过一次「滚进可视区」（那是给键盘 ↑↓ 用的）
    @State private var suppressNextScroll = false

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Rectangle()
                .fill(Design.Palette.hairline)
                .frame(height: Design.Metrics.hairlineWidth)
            list
        }
        .background(Design.Palette.panel)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Design.Palette.hairline)
                .frame(width: Design.Metrics.hairlineWidth)
        }
        .onAppear { installDeleteMonitor() }
        .onDisappear { removeDeleteMonitor() }
        .confirmationDialog(
            pendingDelete.map { "删除《\($0.title)》？" } ?? "删除？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: {
                    if !$0 {
                        pendingDelete = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            if let item = pendingDelete {
                Button("移到废纸篓", role: .destructive) {
                    try? library.delete(id: item.id)
                    pendingDelete = nil
                }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("文件会移入系统废纸篓，可恢复。")
        }
        .alert("无法解析的文件", isPresented: $showFailures) {
            Button("打开资料库目录") { NSWorkspace.shared.open(library.root) }
            Button("好", role: .cancel) {}
        } message: {
            Text(failureDetail())
        }
        .navigationSplitViewColumnWidth(
            min: Design.Metrics.listMinWidth,
            ideal: Design.Metrics.listIdealWidth,
            max: Design.Metrics.listMaxWidth
        )
    }

    // MARK: 搜索

    private var searchField: some View {
        HStack(spacing: Design.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: Design.Metrics.searchIconSize))
                .foregroundStyle(Design.Palette.inkTertiary)
            TextField("搜索标题、正文、标签或链接", text: Binding(
                get: { library.query },
                set: { library.query = $0 }
            ))
            .font(Design.Font.body)
            .textFieldStyle(.plain)
            .tint(Design.Palette.accent)
            .focused($searchFocused)
            .foregroundStyle(Design.Palette.ink)
            .accessibilityLabel("搜索条目")
            .accessibilityIdentifier("wiki-search-field")
            if !library.query.isEmpty {
                Button {
                    library.query = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: Design.Metrics.searchIconSize))
                        .foregroundStyle(Design.Palette.inkTertiary)
                        .frame(width: Design.Metrics.iconButtonSize, height: Design.Metrics.iconButtonSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("清除搜索")
                .accessibilityLabel("清除搜索")
                .accessibilityIdentifier("wiki-search-clear")
            }
        }
        .padding(.horizontal, Design.Spacing.md)
        .frame(height: Design.Metrics.searchFieldHeight)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                .fill(Design.Palette.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                .stroke(
                    searchFocused ? Design.Palette.focus : Design.Palette.hairlineStrong,
                    lineWidth: searchFocused ? Design.Metrics.focusRingWidth : Design.Metrics.hairlineWidth
                )
        )
        .padding(.horizontal, density.listRowHorizontalPadding)
        .padding(.top, Design.Spacing.lg)
        .padding(.bottom, Design.Spacing.sm)
    }

    // MARK: 列表

    private func clearFilters() {
        library.query = ""
        library.scope = .all
    }

    private var list: some View {
        let items = library.filtered
        return Group {
            if !library.hasLoaded {
                ListSkeletonView()
            } else if items.isEmpty, library.totalCount == 0, !library.failures.isEmpty {
                errorState
            } else if items.isEmpty {
                emptyState
            } else {
                VStack(spacing: 0) {
                    if !library.failures.isEmpty {
                        errorBanner
                    }
                    rows(items)
                }
            }
        }
    }

    private func rows(_ items: [WikiItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: density.listRowSpacing, pinnedViews: [.sectionHeaders]) {
                    // 多组才分节（今天/本周/本月/更早）；单组保持平铺
                    let groups = groupedByTime(items)
                    if groups.count > 1 {
                        ForEach(groups, id: \.name) { group in
                            Section {
                                ForEach(group.items) { item in
                                    elementRow(item)
                                        .id(item.id)
                                }
                            } header: {
                                ListSectionHeader(name: group.name, count: group.items.count)
                            }
                        }
                    } else {
                        ForEach(items) { item in
                            elementRow(item)
                                .id(item.id)
                        }
                    }
                }
                .padding(.horizontal, density.listRowHorizontalPadding)
                .padding(.vertical, Design.Spacing.lg)
            }
            .onChange(of: library.selectedID) { _, newID in
                guard let newID else { return }
                // 滚进可视区只服务键盘 ↑↓ 选中的场景
                if suppressNextScroll {
                    suppressNextScroll = false
                } else {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
        .accessibilityIdentifier("wiki-item-list")
    }

    private func elementRow(_ item: WikiItem) -> some View {
        WikiElementRow(
            item: item,
            onOpen: { url in linkOpener.open(url) },
            onToggleStar: {
                _ = try? library.toggleStar(id: item.id)
            },
            onSelect: {
                // 鼠标点击：选中但不牵动滚动条（人已经看着它了）
                suppressNextScroll = true
                library.selectedID = item.id
            },
            onDelete: { pendingDelete = item }
        )
    }

    // MARK: 分组（时间节）

    private static let timeBandOrder = ["今天", "本周", "本月", "更早"]

    private func timeBandName(_ item: WikiItem) -> String {
        let calendar = Calendar.current
        let created = item.created
        if calendar.isDateInToday(created) { return "今天" }
        if calendar.isDate(created, equalTo: .now, toGranularity: .weekOfYear) { return "本周" }
        if calendar.isDate(created, equalTo: .now, toGranularity: .month) { return "本月" }
        return "更早"
    }

    /// 组序固定：今天 → 本周 → 本月 → 更早。
    private func groupedByTime(_ items: [WikiItem]) -> [(name: String, items: [WikiItem])] {
        Dictionary(grouping: items, by: timeBandName)
            .map { (name: $0.key, items: $0.value) }
            .sorted {
                (Self.timeBandOrder.firstIndex(of: $0.name) ?? .max)
                    < (Self.timeBandOrder.firstIndex(of: $1.name) ?? .max)
            }
    }
}

// MARK: - 列表分节头（micro 小灰标签，与侧栏分组标题同一语言；吸顶需实底挡住穿行的卡片）

private struct ListSectionHeader: View {
    let name: String
    let count: Int

    var body: some View {
        HStack(spacing: Design.Spacing.sm) {
            Text(name)
                .font(Design.Font.micro)
                .foregroundStyle(Design.Palette.inkTertiary)
            Spacer(minLength: 0)
            Text("\(count)")
                .font(Design.Font.monoCaption)
                .foregroundStyle(Design.Palette.inkTertiary.opacity(0.7))
        }
        .padding(.horizontal, 2)
        .frame(height: Design.Metrics.sectionHeaderHeight)
        .background(Design.Palette.panel)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name)，\(count) 条")
    }
}

// MARK: - 空态 / 错误态（同文件扩展，保持类型体精简）

extension WikiListView {
    // MARK: 空态（检索无命中 / 目录空 / 星标空分开说）

    private var emptyState: some View {
        let kind = emptyKind
        return VStack(spacing: Design.Spacing.lg) {
            Image(systemName: kind.symbol)
                .font(.system(size: Design.Metrics.emptyIconSize, weight: .light))
                .foregroundStyle(Design.Palette.inkTertiary)
            Text(kind.title)
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
                .multilineTextAlignment(.center)
            VStack(spacing: Design.Spacing.sm) {
                Text(kind.reason(total: library.totalCount))
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
                Text(kind.hint(total: library.totalCount))
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Button {
                performEmptyAction(kind)
            } label: {
                Text(kind.action)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(Design.PrimaryButtonStyle())
            .accessibilityIdentifier("wiki-list-empty-action")
        }
        .frame(maxWidth: Design.Metrics.emptyMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(density.contentPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(kind.title)。\(kind.reason(total: library.totalCount))")
        .accessibilityIdentifier("wiki-list-empty")
    }

    private var emptyKind: EmptyKind {
        if !library.query.isEmpty {
            return .search(library.query)
        }
        switch library.scope {
        case .all:
            return .library
        case .starred:
            return .starred
        case .inbox:
            return .inbox
        case let .directory(path):
            return .directory(path)
        case let .tag(tag):
            return .tag(tag)
        }
    }

    private func performEmptyAction(_ kind: EmptyKind) {
        switch kind {
        case .search, .directory, .tag:
            clearFilters()
        case .inbox, .starred:
            library.scope = .all
        case .library:
            quickCapture.requestBegin()
        }
    }

    // MARK: 错误（parse 失败：深红描边 + 深红底浅色文案）

    private var errorBanner: some View {
        Button {
            showFailures = true
        } label: {
            HStack(spacing: Design.Spacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: Design.Metrics.rowIconSize))
                    .foregroundStyle(Design.Palette.danger)
                Text("\(library.failures.count) 个文件无法解析")
                    .font(Design.Font.caption.weight(.semibold))
                    .foregroundStyle(Design.Palette.errorText)
                Spacer(minLength: 0)
                Text("查看")
                    .font(Design.Font.buttonSmall)
                    .foregroundStyle(Design.Palette.accent)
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
        .padding(.horizontal, density.listRowHorizontalPadding)
        .padding(.bottom, Design.Spacing.sm)
        .accessibilityIdentifier("wiki-parse-banner")
    }

    private var errorState: some View {
        VStack(spacing: Design.Spacing.lg) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: Design.Metrics.emptyIconSize, weight: .light))
                .foregroundStyle(Design.Palette.danger)
            Text("无法读取资料库")
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
            Text("\(library.failures.count) 个 Markdown 文件解析失败。修正 frontmatter 后重试，文件本身不会丢。")
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.errorText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Design.Spacing.sm) {
                Button("重试") { library.refresh() }
                    .buttonStyle(Design.PrimaryButtonStyle())
                    .accessibilityIdentifier("wiki-list-error-retry")
                Button("打开资料库目录") { NSWorkspace.shared.open(library.root) }
                    .buttonStyle(Design.QuietButtonStyle())
            }
        }
        .frame(maxWidth: Design.Metrics.emptyMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(density.contentPadding)
        .accessibilityIdentifier("wiki-list-error")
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

    // MARK: ⌘⌫ 删除选中（编辑文本/搜索框聚焦时放行系统按键）

    private func installDeleteMonitor() {
        guard deleteMonitor == nil else { return }
        deleteMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard isDeleteShortcut(event), let item = library.selection else { return event }
            pendingDelete = item
            return nil
        }
    }

    private func isDeleteShortcut(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), !searchFocused, !isTextEditing else { return false }
        return event.charactersIgnoringModifiers == "\u{7F}"
    }

    private func removeDeleteMonitor() {
        if let deleteMonitor {
            NSEvent.removeMonitor(deleteMonitor)
            self.deleteMonitor = nil
        }
    }

    /// 当前键盘焦点是否落在可编辑文本上：编辑正文时 ⌘⌫ 应交给文本系统。
    private var isTextEditing: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }
}

// MARK: - 空态分类

private enum EmptyKind {
    case search(String)
    case inbox
    case starred
    case directory(String)
    case tag(String)
    case library

    var symbol: String {
        switch self {
        case .search: "magnifyingglass"
        case .inbox: "tray"
        case .starred: "star"
        case .directory: "folder"
        case .tag: "tag"
        case .library: "tray.and.arrow.down"
        }
    }

    var title: String {
        switch self {
        case .search: "没有匹配的条目"
        case .inbox: "待整理已清空"
        case .starred: "还没有星标"
        case .directory: "这个目录还没有条目"
        case .tag: "这个标签还没有条目"
        case .library: "资料库还没有条目"
        }
    }

    func reason(total: Int) -> String {
        switch self {
        case let .search(query): "「\(query)」没有出现在标题、正文、标签或链接里。"
        case .inbox: "新收下的链接会先落在这里，等 agent 归位。"
        case .starred: "在任意条目上点星，常用内容会集中到这里。"
        case .directory: "agent 归位后，条目会按真实文件层级出现在这里。"
        case .tag: "给条目补上这个标签后，这里会按真实计数出现。"
        case .library: "按 ⌘⇧C 收下第一条链接或名称。"
        }
    }

    func hint(total: Int) -> String {
        switch self {
        case .search, .directory, .tag: "清除筛选可回到全部 \(total) 条。"
        case .inbox: "按 ⌘⇧C 收录下一条，再让 agent 归位。"
        case .starred: "星标独立于目录，不会移动文件。"
        case .library: "收录会先进入待整理。"
        }
    }

    var action: String {
        switch self {
        case .search, .directory, .tag: "清除搜索与目录筛选"
        case .inbox, .starred: "浏览全部条目"
        case .library: "收录第一条"
        }
    }
}

// MARK: - 加载骨架（列表形，1:1 行高，1.6s 呼吸，reduced-motion 静态）

private struct ListSkeletonView: View {
    @Environment(\.designDensity) private var density

    var body: some View {
        ScrollView {
            LazyVStack(spacing: density.listRowSpacing) {
                ForEach(0 ..< Design.Metrics.skeletonRowCount, id: \.self) { _ in
                    SkeletonRow()
                }
            }
            .padding(.horizontal, density.listRowHorizontalPadding)
            .padding(.vertical, Design.Spacing.lg)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在加载条目")
        .accessibilityIdentifier("wiki-list-loading")
    }
}

private struct SkeletonRow: View {
    @Environment(\.designDensity) private var density
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            HStack(spacing: Design.Spacing.sm) {
                SkeletonBar(width: Design.Metrics.monogramWidth, height: Design.Metrics.monogramWidth)
                SkeletonBar(width: nil, height: Design.Metrics.skeletonTitleHeight)
                    .frame(maxWidth: Design.Metrics.skeletonTitleMaxWidth)
                Spacer(minLength: 0)
                SkeletonBar(width: Design.Metrics.starHitSize, height: Design.Metrics.ledSize)
            }
            SkeletonBar(width: nil, height: Design.Metrics.skeletonSummaryHeight)
            SkeletonBar(width: nil, height: Design.Metrics.skeletonMetaHeight)
                .frame(maxWidth: Design.Metrics.skeletonMetaMaxWidth)
            Spacer(minLength: 0)
            HStack {
                SkeletonBar(width: Design.Metrics.skeletonMetaMaxWidth / 2, height: Design.Metrics.skeletonMetaHeight)
                Spacer(minLength: 0)
                SkeletonBar(width: Design.Metrics.skeletonDateWidth, height: Design.Metrics.skeletonMetaHeight)
            }
        }
        .padding(Design.Spacing.md)
        .frame(minHeight: density.cardMinHeight, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                .fill(Design.Palette.raised)
                .overlay(
                    RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                        .stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth)
                )
        )
        .opacity(reduceMotion ? Design.Metrics.skeletonStaticOpacity : (lit ? Design.Metrics.skeletonLitOpacity : Design.Metrics.skeletonDimOpacity))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(Design.Motion.skeleton) { lit = true }
        }
    }
}

private struct SkeletonBar: View {
    let width: CGFloat?
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
            .fill(Design.Palette.raised)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

// MARK: - 藏品卡片（骨架 C：容器 + 星标/LED 角行 + 标题 + 摘要 + 元信息脚行）

private struct WikiElementRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.designDensity) private var density
    @Environment(\.linkOpener) private var linkOpener
    @Environment(\.controlActiveState) private var activeState
    @State private var hovering = false

    let item: WikiItem
    let onOpen: (URL) -> Void
    let onToggleStar: () -> Void
    let onSelect: () -> Void
    let onDelete: () -> Void

    private var selected: Bool {
        library.selectedID == item.id
    }

    private var host: String? {
        item.url.flatMap { URL(string: $0)?.host }
    }

    private var summary: String {
        let description = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return description.isEmpty ? (item.site ?? host ?? "") : description
    }

    private struct DirectoryBadge {
        let icon: String
        let text: String
        let isInbox: Bool
    }

    private var dirDisplay: DirectoryBadge {
        let dir = (item.path as NSString).deletingLastPathComponent
        if dir == "_inbox" {
            return DirectoryBadge(icon: "tray.and.arrow.down", text: "待整理", isInbox: true)
        }
        if dir.isEmpty {
            return DirectoryBadge(icon: "tray.full", text: "根目录", isInbox: false)
        }
        return DirectoryBadge(icon: "folder", text: dir, isInbox: false)
    }

    private var metaColor: SwiftUI.Color {
        selected ? Design.Palette.inkSecondary : Design.Palette.inkTertiary
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
    }

    var body: some View {
        // 星标浮在右上角（点击不冒泡到选卡）；卡内顶行给 [LED+星标] 让位
        ZStack(alignment: .topTrailing) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: Design.Spacing.sm) {
                    // 上：favicon + 标题 …… 状态 LED +（让位给）星标
                    HStack(spacing: Design.Spacing.sm) {
                        SiteLogoView(host: host, size: Design.Metrics.monogramWidth)
                        Text(item.title)
                            .font(Design.Font.rowTitle)
                            .foregroundStyle(Design.Palette.ink)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .layoutPriority(1)
                        Spacer(minLength: Design.Spacing.sm)
                        if let status = item.status {
                            Circle()
                                .fill(statusColor(status))
                                .frame(width: Design.Metrics.ledSize, height: Design.Metrics.ledSize)
                                .help("状态：\(status.title)")
                        }
                        Color.clear.frame(width: Design.Metrics.starHitSize, height: Design.Metrics.starHitSize)
                    }
                    // 中：摘要（弹性占位，把脚行压向卡底）
                    if !summary.isEmpty {
                        Text(summary)
                            .font(Design.Font.rowSummary)
                            .foregroundStyle(Design.Palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                    // 下：目录 · 标签 | 日期
                    footer
                }
                .padding(Design.Spacing.md)
                .frame(minHeight: density.cardMinHeight, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(cardShape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(selected ? "已选中" : "")
            .accessibilityIdentifier("wiki-row-\(item.id)")

            starButton
                .padding(Design.Spacing.md)
        }
        .background(cardShape.fill(cardFill))
        .overlay(cardShape.stroke(cardBorder, lineWidth: Design.Metrics.hairlineWidth))
        .onHover { hovering = $0 }
        // 双击 = 打开原链接（原生列表习惯；单击仍是选中）
        .onTapGesture(count: 2) {
            if let url = item.url.flatMap(URL.init(string:)) {
                onOpen(url)
            }
        }
        .contextMenu {
            if let url = item.url.flatMap(URL.init(string:)) {
                Button("打开原链接") { onOpen(url) }
                Button("拷贝链接") { linkOpener.copy(url.absoluteString) }
            }
            Button(item.starred ? "取消星标" : "星标") { onToggleStar() }
            Divider()
            Button("删除", role: .destructive) { onDelete() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wiki-row-container-\(item.id)")
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
            HStack(spacing: Design.Spacing.xs) {
                Image(systemName: dirDisplay.icon)
                    .font(.system(size: Design.Metrics.rowIconSize))
                    .foregroundStyle(dirDisplay.isInbox ? Design.Palette.accent : metaColor)
                Text(dirDisplay.text)
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(dirDisplay.isInbox ? Design.Palette.accent : metaColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if !item.tags.isEmpty {
                Text(tagsText)
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(metaColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: Design.Spacing.sm)
            Text(item.created, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                .font(Design.Font.monoCaption)
                .foregroundStyle(metaColor)
                .lineLimit(1)
        }
    }

    private var tagsText: String {
        let shown = item.tags.prefix(Design.Metrics.rowTagLimit).map { "#\($0)" }
        let rest = item.tags.count - shown.count
        return rest > 0 ? shown.joined(separator: " ") + " +\(rest)" : shown.joined(separator: " ")
    }

    // MARK: 状态与卡片皮

    private func statusColor(_ status: ItemStatus) -> SwiftUI.Color {
        switch status {
        case .wants: Design.Palette.statusWants
        case .tried: Design.Palette.statusTried
        case .using: Design.Palette.statusUsing
        case .abandoned: Design.Palette.statusAbandoned
        }
    }

    private var cardFill: SwiftUI.Color {
        if selected { return isActive ? Design.Palette.selection : Design.Palette.selectionInactive }
        return hovering && isActive ? Design.Palette.raisedHover : Design.Palette.raised
    }

    private var cardBorder: SwiftUI.Color {
        if selected { return Design.Palette.accent.opacity(0.5) }
        return hovering && isActive ? Design.Palette.hairlineStrong : Design.Palette.hairline
    }

    /// 窗口失焦：选中退成系统未强调灰、hover 消隐（原生行为）
    private var isActive: Bool {
        activeState != .inactive
    }

    private var starButton: some View {
        Button(action: onToggleStar) {
            Image(systemName: item.starred ? "star.fill" : "star")
                .font(Design.Font.star)
                .foregroundStyle(item.starred ? Design.Palette.star : (hovering ? Design.Palette.inkSecondary : Design.Palette.inkTertiary))
                .frame(width: Design.Metrics.starHitSize, height: Design.Metrics.starHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.starred ? "取消星标" : "星标")
        .accessibilityLabel(item.starred ? "取消星标" : "星标")
        .accessibilityIdentifier("wiki-row-star-\(item.id)")
    }

    private var accessibilityLabel: String {
        var parts = [item.title]
        if !summary.isEmpty {
            parts.append(summary)
        }
        if let status = item.status {
            parts.append("状态 \(status.title)")
        }
        parts.append(dirDisplay.text)
        parts.append(item.created.formatted(.dateTime.year().month().day()))
        return parts.joined(separator: "，")
    }
}
