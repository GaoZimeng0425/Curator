import SwiftUI

// MARK: - 来源目录的网格区（顶部 tab 条 + 全宽网格；详情浮在右侧；多选时底部出胶囊）

//
// 2026-11-28 用户：「两个单独的目录, 在现在同步的位置, 一个 B 站一个 Dia, 然后顶部有切换 tab ……
// 把每个视频/网址都用 grid 表示 …… 每个页可以点开详情, 右上角有选择收藏, 开启形态, 可以多选,
// 多选状态底部出现一个胶囊, 里面有"全选/收藏/取消"按钮」。
// 这里是两栏里的网格区（「grid 样式」，与库里的网格布局同一个骨架，见 WikiSceneView）：tab 条固定在工具栏下，
// 网格占满侧栏以外的全部宽度并在其下滚动；详情是浮在网格右侧、可收起的浮层（2026-11-29 用户：
// 「新的两个目录, 应该是 gird 样式, 不是单独的两列加固定详情的三栏布局」——此前做成了中栏网格 + 固定详情栏，已改）。
// 状态口径：B 站没登录 / 读不出来 = 整栏说明；某一页读不出来 = 这一页说明 + 重试；其余各页互不影响。

struct SourceBrowserView: View {
    @Environment(SourceBrowser.self) private var browser
    @Environment(WikiLibrary.self) private var library
    @Environment(\.linkOpener) private var linkOpener

    let section: SourceSection
    /// 收藏完成后的结果提示（胶囊位置上出一条，几秒后消失）
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    /// 有条目没收进来：走系统弹窗（与其它收录失败同一口径）
    @State private var failureText: String?

    private var activeShelf: SourceShelf? {
        browser.activeShelf(in: section)
    }

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(SourceTopBar(fill: Design.Palette.surfaceList) {
            SourceShelfBar(section: section)
        })
        .background(Design.Palette.surfaceList)
        .overlay(alignment: .bottom) {
            SourceBottomBar(items: browser.items(in: activeShelf), notice: notice)
        }
        .animation(Design.Motion.detailPanel, value: browser.isSelecting)
        // 工具栏左缘：范围名（「B 站」/「Dia」）＋ 第二行是当前清单与条数（配方见 TagScopeMenu.swift）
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
        .task(id: section) {
            await enter()
        }
        .task(id: activeShelf?.id) {
            // 切到哪一页就拉哪一页（Dia 的书签即时可读，这里实际只对 B 站的清单出网）
            if let shelf = activeShelf {
                browser.loadItemsIfNeeded(shelf)
            }
        }
        // 库里的条目变了（别处收录 / agent 删改）：卡片上的「已在库」跟着重算
        .onChange(of: library.totalCount) {
            browser.invalidateLibraryMemo()
        }
        .onChange(of: browser.reportToken) {
            report()
        }
        .sheet(isPresented: Binding(
            get: { browser.showsBilibiliLogin },
            set: { browser.showsBilibiliLogin = $0 }
        )) {
            BilibiliLoginSheet()
        }
        .alert(
            "有些条目没收进来",
            isPresented: Binding(
                get: { failureText != nil },
                set: {
                    if !$0 {
                        failureText = nil
                    }
                }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(failureText ?? "")
        }
        .accessibilityIdentifier("source-browser")
    }

    /// 工具栏左缘标题的第二行：「Develop · 248 条」；还没拉到的清单不带条数
    private var subtitle: String? {
        guard let shelf = activeShelf else { return nil }
        if let count = browser.load(of: shelf).items?.count ?? shelf.count {
            return "\(shelf.title) · \(count.formatted()) 条"
        }
        return shelf.title
    }

    /// 进目录：详情与多选都不带过来，然后读这个目录
    private func enter() async {
        browser.select(nil)
        browser.isSelecting = false
        await browser.load(section: section)
        if let shelf = browser.activeShelf(in: section) {
            browser.loadItemsIfNeeded(shelf)
        }
    }

    /// 一批收藏收尾：有失败走系统弹窗，否则在底部出一条结果提示
    private func report() {
        guard let report = browser.lastReport else { return }
        if report.failed > 0 {
            failureText = Self.failureMessage(report)
            return
        }
        notice = Self.summary(report)
        noticeTask?.cancel()
        noticeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Design.Metrics.sourceNoticeSeconds))
            if !Task.isCancelled {
                notice = nil
            }
        }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        let shelves = browser.shelves(in: section)
        if shelves.isEmpty {
            sectionState
        } else if let shelf = browser.activeShelf(in: section) {
            shelfContent(shelf)
        }
    }

    private func shelfContent(_ shelf: SourceShelf) -> some View {
        VStack(spacing: 0) {
            if let note = shelfNote(shelf) {
                noteRow(note)
            }
            let items = browser.items(in: shelf)
            switch browser.load(of: shelf) {
            case .idle, .loading:
                ProgressView()
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("正在读取")
            case let .failed(message):
                stateView(
                    title: "这一页读不出来",
                    symbol: "exclamationmark.triangle",
                    message: message,
                    action: "重试"
                ) {
                    browser.retry(shelf)
                }
            case .loaded:
                if items.isEmpty {
                    emptyState(shelf)
                } else {
                    grid(items)
                }
            }
        }
    }

    private func grid(_ items: [SourceItem]) -> some View {
        ScrollView {
            LazyVGrid(columns: gridItems, alignment: .leading, spacing: Design.Metrics.gridSpacing) {
                ForEach(items) { item in
                    SourceItemCard(
                        item: item,
                        isSelected: !browser.isSelecting && browser.selectedItem?.id == item.id,
                        isPicked: browser.isSelecting && browser.selectedItemIDs.contains(item.id),
                        isSelecting: browser.isSelecting,
                        isInLibrary: browser.isInLibrary(item),
                        onTap: {
                            if browser.isSelecting {
                                browser.togglePicked(item)
                            } else {
                                browser.select(item)
                            }
                        },
                        onOpen: { url in linkOpener.open(url) },
                        onCopy: { url in linkOpener.copy(url.absoluteString) },
                        onCollect: { browser.collect([item]) },
                        onReveal: { browser.revealInLibrary(item) }
                    )
                    .equatable()
                    .id(item.id)
                }
            }
            // 左右等宽边距；右侧同时满足「滚动条永远留位」（gridPadding ≥ scrollerGutter）。
            // 多选时底部给胶囊让出位置，最后一行卡片不被它压住
            .padding(.horizontal, Design.Metrics.gridPadding)
            .padding(.top, Design.Spacing.sm)
            .padding(.bottom, browser.isSelecting ? Design.Metrics.sourceBarClearance : Design.Metrics.gridPadding)
        }
        // 点卡片以外的空白（卡缝、底部留白）收起详情浮层；卡片自己的点按手势优先，点卡片不会触发这里
        .contentShape(Rectangle())
        .onTapGesture {
            if !browser.isSelecting {
                browser.select(nil)
            }
        }
        .accessibilityIdentifier("source-grid")
    }

    private var gridItems: [GridItem] {
        [GridItem(
            .adaptive(minimum: Design.Metrics.gridCardMinWidth, maximum: Design.Metrics.gridCardMaxWidth),
            spacing: Design.Metrics.gridSpacing,
            alignment: .top
        )]
    }

    /// 页内说明只在有书签文件读不出时出现（如实报出，不静默）。
    /// 「打开的网址」原先有一行「Dia 里共开着 N 个标签页，其中 M 个就是收藏里的页」——
    /// 2026-11-29 用户：「打开的网址下面有一行备注, 删除掉」
    private func shelfNote(_ shelf: SourceShelf) -> String? {
        guard shelf.section == .dia, !browser.unreadableBookmarks.isEmpty else { return nil }
        return Self.unreadableMessage(browser.unreadableBookmarks)
    }

    private func noteRow(_ text: String) -> some View {
        Text(text)
            .font(Design.Font.caption)
            .foregroundStyle(Design.Palette.inkTertiary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Design.Metrics.gridPadding)
            .padding(.trailing, Design.Metrics.scrollerGutter)
            .padding(.bottom, Design.Spacing.xs)
            .accessibilityIdentifier("source-shelf-note")
    }

    // MARK: 整栏说明（B 站没登录 / 读不出来 / 没有清单）

    @ViewBuilder
    private var sectionState: some View {
        switch section {
        case .dia:
            stateView(
                title: "Dia 里没有书签",
                symbol: "book",
                message: Self.unreadableMessage(browser.unreadableBookmarks),
                action: "重试"
            ) {
                Task { await browser.refresh(section: .dia) }
            }
        case .bilibili:
            switch browser.bilibiliState {
            case .idle, .loading:
                VStack(spacing: Design.Spacing.lg) {
                    ProgressView()
                        .controlSize(.large)
                    Text("正在查 B 站登录态…")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loggedOut:
                stateView(
                    title: "还没有登录 B 站",
                    symbol: "person.crop.circle",
                    message: "登录后才能读你的稍后再看和收藏夹。",
                    action: "登录 B 站…"
                ) {
                    browser.showsBilibiliLogin = true
                }
            case let .failed(message):
                stateView(
                    title: "B 站读不出来",
                    symbol: "exclamationmark.triangle",
                    message: message,
                    action: "重试"
                ) {
                    Task { await browser.refresh(section: .bilibili) }
                }
            case .loggedIn:
                stateView(
                    title: "B 站里没有可看的清单",
                    symbol: "tv",
                    message: "收藏夹和稍后再看都是空的。",
                    action: nil,
                    handler: {}
                )
            }
        }
    }

    private func emptyState(_ shelf: SourceShelf) -> some View {
        let title = switch shelf.kind {
        case .bilibiliWatchLater: "稍后再看是空的"
        case .bilibiliFolder: "这个收藏夹是空的"
        case .diaBookmarks, .diaLooseBookmarks: "这一页没有书签"
        case .diaOpenTabs: "没有开着、又不在收藏里的网址"
        }
        return ContentUnavailableView(title, systemImage: "tray", description: Text("换个清单看看。"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 整栏说明：图标 + 标题 + 原因 + 一个动作（没有动作就不出按钮）
    private func stateView(
        title: LocalizedStringKey,
        symbol: String,
        message: String,
        action: LocalizedStringKey?,
        handler: @escaping () -> Void
    ) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            if let action {
                Design.GlassButton(action, prominent: true, action: handler)
                    .padding(.top, Design.Spacing.sm)
            }
        }
    }

    private static func unreadableMessage(_ unreadable: [String]) -> String {
        unreadable.isEmpty
            ? "Dia 的书签文件里还没有任何收藏。"
            : "有 \(unreadable.count) 份 Dia 书签文件读不出来：\(unreadable.joined(separator: "、"))"
    }

    /// 结果提示：「已收下 5 条到「待整理」，2 条已在库」——只写真实发生的那些数
    static func summary(_ report: SourceBrowser.CollectReport) -> String {
        var parts: [String] = []
        if report.created > 0 {
            parts.append("已收下 \(report.created.formatted()) 条到「待整理」")
        }
        if report.existing > 0 {
            parts.append("\(report.existing.formatted()) 条已在库")
        }
        if report.stopped > 0 {
            parts.append("\(report.stopped.formatted()) 条没来得及收")
        }
        return parts.isEmpty ? "没有要收的条目" : parts.joined(separator: "，")
    }

    static func failureMessage(_ report: SourceBrowser.CollectReport) -> String {
        var lines = ["\(report.failed.formatted()) 条没收进来，其余 \(report.created.formatted()) 条已在「待整理」。"]
        lines += report.failures.prefix(3)
        if report.failures.count > 3 {
            lines.append("…另 \(report.failures.count - 3) 条")
        }
        return lines.joined(separator: "\n")
    }
}
