import SwiftUI

// MARK: - 来源目录的网格区（顶部 tab 条 + 全宽网格；详情浮在右侧；多选时底部出胶囊）

//
// 2026-11-28 用户：「两个单独的目录, 在现在同步的位置, 一个 B 站一个 Dia, 然后顶部有切换 tab ……
// 把每个视频/网址都用 grid 表示 …… 每个页可以点开详情, 右上角有选择收藏, 开启形态, 可以多选,
// 多选状态底部出现一个胶囊, 里面有"全选/收藏/取消"按钮」。
// 这里是两栏里的网格区（「grid 样式」，与库里的网格布局同一个骨架，见 WikiSceneView）：tab 条固定在工具栏下，
// 网格占满侧栏以外的全部宽度并在其下滚动；详情是浮在网格右侧、可收起的浮层（2026-11-29 用户：
// 「新的两个目录, 应该是 gird 样式, 不是单独的两列加固定详情的三栏布局」——此前做成了中栏网格 + 固定详情栏，已改）。
// 2026-11-29 用户（原话见 SourceBrowser 文件头）：网格里显示的是上次「同步」保存下来的列表——进目录不联网；
// 点「同步」才重拉并覆盖。同步只保存列表，不收任何东西。
// 状态口径：没保存过列表（没同步过 / B 站没登录 / 第一次同步就失败）= 整栏说明；
// 有保存的列表而后来同步失败 = 网格照常显示旧列表，原因在底部胶囊里。

struct SourceBrowserView: View {
    @Environment(SourceBrowser.self) private var browser
    @Environment(WikiLibrary.self) private var library
    @Environment(\.linkOpener) private var linkOpener

    let section: SourceSection
    /// 收藏完成 / 同步完成后的一条结果提示（胶囊位置上出，几秒后消失）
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
            SourceBottomBar(section: section, items: browser.visibleItems(in: activeShelf), notice: notice)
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
            // 搜索框贴工具栏右缘（2026-12-02 用户：「加个快捷键, cmd+f 聚焦搜索框」）：与库里同一个 ToolbarSearchField，
            // 筛的是当前清单；弹性间隔把它推到栏右缘（配方同列表模式的详情栏）。⌘F 走同一个通知
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.flexible, placement: .primaryAction)
            }
            ToolbarItem(placement: .primaryAction) {
                ToolbarSearchField(
                    text: Binding(get: { browser.query }, set: { browser.query = $0 }),
                    placeholder: "搜索这个清单",
                    accessibilityID: "source-search-field"
                )
            }
        }
        .task(id: section) {
            enter()
        }
        // 库里的条目变了（别处收录 / agent 删改）：卡片上的「已在库」跟着重算
        .onChange(of: library.totalCount) {
            browser.invalidateLibraryMemo()
        }
        .onChange(of: browser.reportToken) {
            report()
        }
        .onChange(of: browser.syncToken) {
            synced()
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

    /// 工具栏左缘标题的第二行：「Develop · 248 条」（GitHub 是「星标 · 408 条」）；
    /// 搜索时写成「星标 · 12 / 408 条」（筛剩的 / 这页一共的）
    private var subtitle: String? {
        guard let shelf = activeShelf else { return nil }
        let total = browser.items(in: shelf).count
        guard !browser.query.isEmpty else {
            return "\(shelf.title) · \(total.formatted()) 条"
        }
        return "\(shelf.title) · \(browser.visibleItems(in: shelf).count.formatted()) / \(total.formatted()) 条"
    }

    /// 进目录：详情与多选都不带过来，然后读保存下来的列表（不联网）
    private func enter() {
        browser.select(nil)
        browser.isSelecting = false
        browser.load(section: section)
    }

    /// 一批收藏收尾：有失败走系统弹窗，否则在底部出一条结果提示
    private func report() {
        guard let report = browser.lastReport else { return }
        if report.failed > 0 {
            failureText = Self.failureMessage(report)
            return
        }
        showNotice(Self.summary(report))
    }

    /// 一次同步收尾：做成了在底部出一条提示；没做成时原因已经在这个目录的状态里（整栏说明或底部胶囊）
    private func synced() {
        guard browser.syncFailure(in: section) == nil, let outcome = browser.lastSyncOutcome(in: section) else { return }
        if outcome == .syncedOpenTabsUnavailable {
            showNotice("已同步。Dia 没在运行，「打开的网址」这次是空的")
        } else {
            showNotice("已同步，列表已保存到本地")
        }
    }

    private func showNotice(_ text: String) {
        notice = text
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
        if browser.shelves(in: section).isEmpty {
            if browser.syncingSection == section {
                // 同步进行中：整栏说明换成骨架（2026-12-01 用户：「在点同步的时候, 中心的 Empty 状态应该变为骨架屏」）
                GridSkeletonView(label: "正在同步\(section.title)", accessibilityID: "source-syncing")
            } else {
                sectionState
            }
        } else if let shelf = activeShelf {
            shelfContent(shelf)
        }
    }

    private func shelfContent(_ shelf: SourceShelf) -> some View {
        VStack(spacing: 0) {
            if let note = shelfNote {
                noteRow(note)
            }
            let saved = browser.items(in: shelf)
            let items = browser.visibleItems(in: shelf)
            if items.isEmpty {
                if saved.isEmpty {
                    emptyState(shelf)
                } else {
                    // 这页有东西，只是搜索词把它们全筛掉了
                    EmptyStateView(
                        symbol: "magnifyingglass",
                        title: "没有匹配的条目",
                        reason: "「\(browser.query)」没有出现在标题、简介、作者或链接里。"
                    )
                }
            } else {
                grid(items)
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
            // 多选、同步中、底部有胶囊时，给胶囊让出位置，最后一行卡片不被它压住
            .padding(.horizontal, Design.Metrics.gridPadding)
            .padding(.top, Design.Spacing.sm)
            .padding(.bottom, bottomClearance ? Design.Metrics.sourceBarClearance : Design.Metrics.gridPadding)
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

    /// 这个目录的底部此刻有没有浮着的胶囊（多选按钮组 / 同步中 / 同步没做成的原因 / 结果提示）
    private var bottomClearance: Bool {
        browser.isSelecting || browser.isCollecting || browser.syncingSection == section
            || browser.syncFailure(in: section) != nil || notice != nil
    }

    /// 页内说明只在有书签文件读不出时出现（如实报出，不静默）。
    /// 「打开的网址」原先有一行「Dia 里共开着 N 个标签页，其中 M 个就是收藏里的页」——
    /// 2026-11-29 用户：「打开的网址下面有一行备注, 删除掉」
    private var shelfNote: String? {
        let unreadable = browser.unreadableBookmarkFiles(in: section)
        return unreadable.isEmpty ? nil : Self.unreadableMessage(unreadable)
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

    // MARK: 整栏说明（没保存过列表：没同步过 / B 站没登录 / 第一次同步就失败 / 来源里没有清单）

    @ViewBuilder
    private var sectionState: some View {
        switch section {
        case .dia:
            if browser.hasSnapshot(.dia) {
                stateView(
                    title: "Dia 里没有可看的清单",
                    symbol: "book",
                    message: "书签是空的，也没有开着、又不在书签里的网址。",
                    action: "同步",
                    handler: sync
                )
            } else {
                neverSyncedView
            }
        case .bilibili:
            switch browser.bilibiliState {
            case .loggedOut:
                stateView(
                    title: "还没有登录 B 站",
                    symbol: "person.crop.circle",
                    message: "登录后才能同步你的稍后再看和收藏夹。",
                    action: "登录 B 站…"
                ) {
                    browser.showsBilibiliLogin = true
                }
            case let .failed(message):
                stateView(
                    title: "B 站读不出来",
                    symbol: "exclamationmark.triangle",
                    message: message,
                    action: "重试",
                    handler: sync
                )
            case .neverSynced:
                neverSyncedView
            case .loggedIn:
                // 同步过、收藏夹和稍后再看都是空的
                stateView(
                    title: "B 站里没有可看的清单",
                    symbol: "tv",
                    message: "收藏夹和稍后再看都是空的。",
                    action: "同步",
                    handler: sync
                )
            }
        case .github:
            // GitHub 不自己管登录态：没装 gh / 没登录 / 令牌过期都是同步失败，原因在失败里带着下一步该做什么
            if browser.hasSnapshot(.github) {
                stateView(
                    title: "GitHub 里还没有星标",
                    symbol: "star",
                    message: "在 GitHub 上星标过仓库之后，再点「同步」。",
                    action: "同步",
                    handler: sync
                )
            } else if let failure = browser.syncFailure(in: .github) {
                stateView(
                    title: "GitHub 读不出来",
                    symbol: "exclamationmark.triangle",
                    message: failure,
                    action: "重试",
                    handler: sync
                )
            } else {
                neverSyncedView
            }
        }
    }

    /// 还没同步过：说明同步做什么（只保存列表，手机上也能看），给一个「同步」
    private var neverSyncedView: some View {
        stateView(
            title: "还没有同步过",
            symbol: "arrow.triangle.2.circlepath",
            message: "点「同步」把\(section.title)的列表拉下来并保存到本地，手机上也能看。",
            action: "同步",
            handler: sync
        )
    }

    private func sync() {
        Task { await browser.sync(section: section) }
    }

    private func emptyState(_ shelf: SourceShelf) -> some View {
        let title = switch shelf.kind {
        case .bilibiliWatchLater: "稍后再看是空的"
        case .bilibiliFolder: "这个收藏夹是空的"
        case .diaBookmarks, .diaLooseBookmarks: "这一页没有书签"
        case .diaOpenTabs: "没有开着、又不在收藏里的网址"
        case .githubStars: "还没有星标仓库"
        }
        return EmptyStateView(symbol: "tray", title: title, reason: "换个清单看看。")
    }

    /// 整栏说明：图标 + 标题 + 原因 + 一个动作（没有动作就不出按钮）
    private func stateView(
        title: String,
        symbol: String,
        message: String,
        action: String?,
        handler: @escaping () -> Void
    ) -> some View {
        EmptyStateView(symbol: symbol, title: title, reason: message) {
            if let action {
                Design.GlassButton(LocalizedStringKey(action), prominent: true, action: handler)
                    .disabled(browser.syncingSection != nil)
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
