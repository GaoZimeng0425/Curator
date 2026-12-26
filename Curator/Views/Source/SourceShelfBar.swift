import SwiftUI

// MARK: - 来源目录的顶部 tab 条（清单切换 + 同步 + 「选择」）与底部的玻璃胶囊（多选 / 同步状态 / 结果提示）

//
// 2026-11-28 用户：「顶部有切换 tab …… 右上角有选择收藏, 开启形态, 可以多选, 多选状态底部出现一个胶囊,
// 里面有"全选/收藏/取消"按钮」。
// tab = 标准 tab（胶囊分段 CapsuleSegmentPicker，与详情页同一个组件；2026-11-29 用户：「我们的 tab 有标准 tab」——
// 此前这里拿系统分段控件另拼了一套，已换）；段多到一行放不下时整条横向滚动。
// 按钮 = 胶囊形、与 tab 同一种玻璃（Design.GlassButton）。
// 「同步」（2026-11-29 用户：「我点同步, 是把列表同步成最新的, 不是进收藏, 同步和现在的刷新是同一个功能. 应该删除一个.
// 同步以后, 把最新列表落库, 不是进收藏, 这样我在手机上也能看」）：就是原来的「刷新」+ 把拉到的列表保存到本地；
// 不收任何东西——收藏永远由用户自己点。原来的「刷新」按钮已删。
// 多选时的操作区 = 一条浮起的玻璃胶囊，里面「全选 / 收藏 / 取消」是纯文字按钮、发丝线隔开，字一律墨色。
// 2026-11-29 用户对它的三轮口径：①「这个太小了, size 放大, 不是按钮组, 而是一个单独的浮动 dock, 而且不应该有蓝色」
// ——我把「浮动 dock」做成了「玻璃底座 + 各自独立的玻璃按钮」，他又说 ②「这个 dock 不好看, 改为按钮组吧, 比之前大就行」。
// 所以现行 = 第一版的按钮组，比第一版大一圈（字 13 → 15pt、内边距 12×8 → 16×10）；第一版「收藏」用了强调色
// （当时跟随系统，是蓝），现在也是墨色、只是字重粗一档。

// MARK: - 顶部 tab 条

struct SourceShelfBar: View {
    @Environment(SourceBrowser.self) private var browser

    let section: SourceSection

    private var shelves: [SourceShelf] {
        browser.shelves(in: section)
    }

    private var activeShelf: SourceShelf? {
        browser.activeShelf(in: section)
    }

    var body: some View {
        HStack(spacing: Design.Spacing.sm) {
            ScrollView(.horizontal, showsIndicators: false) {
                if shelves.isEmpty {
                    statusText
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    tabs
                }
            }
            // 一行放不下时，还能滑的那一侧渐隐（2026-12-01 用户：「横向滚动也应该有阴影」）
            .horizontalScrollEdgeFade()
            Design.GlassButton(browser.syncingSection == section ? "同步中…" : "同步") {
                Task { await browser.sync(section: section) }
            }
            .disabled(browser.isBusy)
            .help("把这个目录的列表更新到最新并保存到本地")
            .accessibilityIdentifier("source-sync")
            Design.GlassButton(browser.isSelecting ? "完成" : "选择", prominent: browser.isSelecting) {
                browser.isSelecting.toggle()
            }
            .disabled(browser.isBusy || browser.visibleItems(in: activeShelf).isEmpty)
            .help(browser.isSelecting ? "退出多选" : "多选，一次收多条")
            .accessibilityIdentifier(browser.isSelecting ? "source-select-done" : "source-select")
        }
        .padding(.leading, Design.Metrics.listEdgePadding)
        .padding(.trailing, Design.Metrics.scrollerGutter)
        .padding(.vertical, Design.Metrics.sourceBarVerticalPadding)
    }

    /// 标准 tab（胶囊分段）：按内容宽度排，一行放不下就整条横向滚动
    private var tabs: some View {
        CapsuleSegmentPicker(
            segments: shelves.map { CapsuleSegment(value: $0.id, title: $0.title) },
            selection: selection,
            identifier: "source-shelf-tabs"
        )
    }

    private var selection: Binding<String?> {
        Binding(
            get: { activeShelf?.id },
            set: { id in
                if let shelf = shelves.first(where: { $0.id == id }) {
                    browser.selectShelf(shelf)
                }
            }
        )
    }

    /// 没有清单可列时 tab 条位置上的一行字（整栏说明在内容区）——各来源说各的
    private var statusText: some View {
        Text(browser.statusLine(in: section))
            .font(Design.Font.body)
            .foregroundStyle(Design.Palette.inkSecondary)
            .frame(height: Design.Metrics.buttonHeight)
    }
}

// MARK: - 底部的玻璃胶囊（多选时的全选 / 收藏 / 取消；同步中；上次同步没做成的原因；收完出一行结果提示）

struct SourceBottomBar: View {
    @Environment(SourceBrowser.self) private var browser

    /// 这个底部胶囊属于哪个目录：同步状态与同步的原因只在对应的那个目录里出
    let section: SourceSection
    /// 当前清单的条目（全选的范围）
    let items: [SourceItem]
    /// 收藏完成后的结果提示；nil = 不显示
    let notice: String?

    private var pickedCount: Int {
        browser.pickedItems(in: items).count
    }

    var body: some View {
        Group {
            if browser.isSelecting {
                selectionBar
            } else if browser.syncingSection == section {
                loadingBar("正在同步…")
                    .accessibilityIdentifier("source-syncing")
            } else if browser.isCollecting {
                // 没进多选、从卡片右键或详情里收的那一条：多选时的进度条不在，这里转圈
                loadingBar("正在收藏…")
                    .accessibilityIdentifier("source-collecting")
            } else if let failure = syncFailureText {
                noticeBar(failure)
                    .accessibilityIdentifier("source-sync-failure")
            } else if let notice {
                noticeBar(notice)
            }
        }
        .padding(.bottom, Design.Metrics.sourceBarBottomPadding)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .animation(Design.Motion.toast, value: notice)
        .animation(Design.Motion.toast, value: browser.syncingSection)
        .animation(Design.Motion.toast, value: browser.isCollecting)
        .animation(Design.Motion.toast, value: browser.syncFailure(in: section))
        .accessibilityIdentifier("source-bottom-bar")
    }

    /// 有保存的列表、但上一次同步没做成：底部说明原因（网格照常显示旧列表）。
    /// 没保存过时原因由整栏说明给，这里不重复
    private var syncFailureText: String? {
        guard let failure = browser.syncFailure(in: section), browser.hasSnapshot(section) else { return nil }
        return "上次同步没做成：\(failure)"
    }

    /// 多选按钮组：[全选] │ [收藏 n] │ [取消]；收藏进行中换成 [进度] │ [停止]
    private var selectionBar: some View {
        HStack(spacing: 0) {
            if browser.isCollecting {
                progress
            } else {
                barButton(browser.areAllPicked(in: items) ? "取消全选" : "全选") {
                    browser.pickAll(in: items)
                }
                .keyboardShortcut("a", modifiers: .command)
                .accessibilityIdentifier("source-pick-all")
            }
            divider
            if browser.isCollecting {
                barButton("停止") {
                    browser.stopCollecting()
                }
                .accessibilityIdentifier("source-collect-stop")
            } else {
                // 主操作：同一种墨色，字重粗一档（不用强调色——琥珀只表示选中与星标）
                barButton(pickedCount > 0 ? "收藏 \(pickedCount)" : "收藏", isPrimary: true) {
                    browser.collect(browser.pickedItems(in: items))
                }
                .disabled(pickedCount == 0)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("source-collect")
            }
            divider
            // 收藏进行中不能退出多选（进度与「停止」只在这一条里）：按钮置灰，Esc 也跟着不响应
            barButton("取消") {
                browser.isSelecting = false
            }
            .disabled(browser.isCollecting)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("source-select-cancel")
        }
        .modifier(SourceGlassCapsule())
    }

    /// 收藏进度：进度条与数字都是墨色
    private var progress: some View {
        let progress = browser.runner.progress
        return HStack(spacing: Design.Spacing.sm) {
            ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                .tint(Design.Palette.ink)
                .frame(width: Design.Metrics.sourceProgressWidth)
            Text("\(progress.done.formatted()) / \(progress.total.formatted())")
                .font(Design.Font.sourceBarButton)
                .monospacedDigit()
                .foregroundStyle(Design.Palette.ink)
        }
        .padding(.horizontal, Design.Metrics.sourceBarPaddingH)
        .padding(.vertical, Design.Metrics.sourceBarPaddingV)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("正在收 \(progress.done) / \(progress.total)")
    }

    private func barButton(
        _ title: LocalizedStringKey,
        isPrimary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(isPrimary ? Design.Font.sourceBarButton.weight(.semibold) : Design.Font.sourceBarButton)
                .foregroundStyle(Design.Palette.ink)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Design.Metrics.sourceBarPaddingH)
        .padding(.vertical, Design.Metrics.sourceBarPaddingV)
        .contentShape(Rectangle())
    }

    private func loadingBar(_ text: String) -> some View {
        HStack(spacing: Design.Spacing.sm) {
            ProgressView()
                .controlSize(.small)
            Text(text)
                .font(Design.Font.sourceBarButton)
                .foregroundStyle(Design.Palette.ink)
        }
        .padding(.horizontal, Design.Metrics.sourceBarPaddingH)
        .padding(.vertical, Design.Metrics.sourceBarPaddingV)
        .modifier(SourceGlassCapsule())
        .accessibilityElement(children: .combine)
    }

    private func noticeBar(_ text: String) -> some View {
        Text(text)
            .font(Design.Font.sourceBarButton)
            .foregroundStyle(Design.Palette.ink)
            .padding(.horizontal, Design.Metrics.sourceBarPaddingH)
            .padding(.vertical, Design.Metrics.sourceBarPaddingV)
            .modifier(SourceGlassCapsule())
    }

    private var divider: some View {
        Rectangle()
            .fill(Design.Palette.hairlineStrong)
            .frame(width: Design.Metrics.hairlineWidth, height: Design.Metrics.sourceBarDividerHeight)
            .accessibilityHidden(true)
    }
}

// MARK: - 玻璃胶囊底（26+ 系统 Liquid Glass；更早系统退回模糊材质 + 分隔线描边）

struct SourceGlassCapsule: ViewModifier {
    func body(content: Content) -> some View {
        let shape = Capsule(style: .continuous)
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.separator, lineWidth: Design.Metrics.hairlineWidth))
        }
    }
}

// MARK: - 固定在工具栏下的顶栏（tab 条）：背后铺与所在栏同色的 ToolbarBand，下缘渐隐

/// 与详情页头（WikiDetailView 的 PinnedHeaderBar）同一种结构：macOS 26+ 走 safeAreaBar，
/// 更早系统退回 safeAreaInset + 系统栏材质。
struct SourceTopBar<Bar: View>: ViewModifier {
    let fill: Color
    @ViewBuilder let bar: () -> Bar

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.safeAreaBar(edge: .top) {
                bar()
                    .frame(maxWidth: .infinity)
                    .background {
                        ToolbarBand(fill: fill).ignoresSafeArea(edges: .top)
                    }
            }
        } else {
            content.safeAreaInset(edge: .top, spacing: 0) {
                bar()
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
        }
    }
}
