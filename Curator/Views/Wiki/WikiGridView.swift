import AppKit
import SwiftUI

// MARK: - 网格视图（侧栏 + 全宽卡片网格；详情浮在右侧）

//
// 2026-11-16 用户裁决：列表 / 网格可切换；网格卡片 = 预览图 / 标题 / 摘要。
// - 布局：网格模式下场景变两栏，详情浮在网格右侧（可收起、Esc 收起），单击选卡即展开，网格宽度不变；
// - 图源：页面声明的预览图（og:image 等），封面 / 本地图优先；地址由 PreviewImageResolver 解析，下载缓存交给 Kingfisher，抓不到退回站点图标；
// - 分节：与列表同一套时间分节 + safeAreaBar 当前分节栏；
// - 行为与列表卡片一致：单击选中、双击打开原链接、右键菜单、悬停不变色；
// - 键盘：←→ 逐张、↑↓ 按列数跨行（列数由这里量出、交给场景层键盘监听）。

enum WikiLayout: String, CaseIterable {
    case list, grid
}

extension EnvironmentValues {
    /// 详情工具栏是否带「收录」按钮：网格模式下详情在可收起的浮层里，收录按钮由网格自己挂
    @Entry var showsCaptureButton = true
    /// 详情编辑状态的外部持有者：网格模式下「编辑 / 完成」在网格工具栏、表单在详情浮层里，共用一份；
    /// nil = 详情自己持有（列表模式）
    @Entry var detailEditing: Binding<Bool>?
    /// 详情在网格模式的浮层里：不铺底色，透出浮层的系统材质
    @Entry var detailInFloatingPanel = false
}

struct WikiGridView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.linkOpener) private var linkOpener

    @Binding var columns: Int
    @Binding var detailPanelShown: Bool
    @Binding var isEditing: Bool

    @State private var pendingDelete: WikiItem?
    /// 鼠标点选置位：跳过一次「滚进可视区」（那是给键盘用的）
    @State private var suppressNextScroll = false
    @State private var crossedBands: Set<WikiQuery.TimeBand> = []
    @State private var scrollTopInset: CGFloat = 0

    var body: some View {
        content
            .background(Design.Palette.surfaceList)
            // 与列表模式同一排法（2026-11-26 用户裁决，requirements §5.0 P6）：左缘 [范围名] [列表/网格]；
            // [打开 · 更多] [收录] [详情开关] [搜索框] 贴右——搜索框是自绘的，原因见 ToolbarSearchField。
            // 范围名用自绘条目、不用系统窗口标题：系统标题后面自带一段弹性空隙，会和下面的弹性间隔平分空间，
            // 切换按钮就被挤到右边去了（2026-11-26 用户：「grid 时候在右侧，都应该在左侧」）。
            // 整簇只挂在这里、顺序固定，不随详情浮层收起展开变化（未选中时条目动作置灰）
            .toolbar {
                if #available(macOS 26.0, *) {
                    ToolbarItem(placement: .navigation) {
                        ScopeTitleLabel(band: "\(library.filtered.count.formatted()) 条")
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .navigation) {
                        ScopeTitleLabel(band: "\(library.filtered.count.formatted()) 条")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    LayoutModePicker()
                }
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                }
                ItemActionsToolbar(
                    item: library.selection,
                    isEditing: $isEditing,
                    onOpen: { linkOpener.open($0) },
                    onCopy: { linkOpener.copy($0.absoluteString) },
                    onEdit: {
                        // 编辑表单在详情浮层里：收起时先展开
                        detailPanelShown = true
                        isEditing = true
                    },
                    onDelete: { item in
                        // 先退出编辑（触发详情落盘），再确认删除
                        isEditing = false
                        pendingDelete = item
                    }
                )
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        quickCapture.requestBegin()
                    } label: {
                        Label("收录", systemImage: "plus")
                    }
                    .help("打开快捷收录面板，剪贴板链接自动预填")
                    .accessibilityIdentifier("wiki-add-button")
                }
                DetailPanelToggleToolbar(isShown: $detailPanelShown, hasSelection: library.selectedID != nil)
                if #available(macOS 26.0, *) {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .primaryAction) {
                    ToolbarSearchField(collapsible: false)
                }
            }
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
    }

    @ViewBuilder
    private var content: some View {
        let items = library.filtered
        if !library.hasLoaded {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty {
            // 空态与中栏列表同一个组件（WikiEmptyState）。别换回系统 ContentUnavailableView：它在 macOS 上
            // 不撑满所在栏（给 2340×1300 只报 400×165），本栏底色会只涂中间一块，叠在上面的详情浮层也被它框住
            WikiEmptyState(accessibilityID: "wiki-grid-empty")
        } else {
            grid(items)
        }
    }

    // MARK: 网格

    private static var usesBandBar: Bool {
        if #available(macOS 26.0, *) {
            return true
        }
        return false
    }

    private var gridItems: [GridItem] {
        [GridItem(
            .adaptive(minimum: Design.Metrics.gridCardMinWidth, maximum: Design.Metrics.gridCardMaxWidth),
            spacing: Design.Metrics.gridSpacing,
            alignment: .top
        )]
    }

    private func grid(_ items: [WikiItem]) -> some View {
        let groups = WikiQuery.timeBands(items)
        let grouped = groups.count > 1
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: gridItems, alignment: .leading, spacing: Design.Metrics.gridSpacing) {
                    if grouped {
                        ForEach(Array(groups.enumerated()), id: \.element.band) { index, group in
                            Section {
                                ForEach(group.items) { card($0) }
                            } header: {
                                if index > 0 || !Self.usesBandBar {
                                    bandHeader(group.band, count: group.items.count)
                                }
                            }
                        }
                    } else {
                        ForEach(items) { card($0) }
                    }
                }
                // 左右等宽边距；右侧同时满足「滚动条永远留位」（gridPadding ≥ scrollerGutter）
                .padding(.horizontal, Design.Metrics.gridPadding)
                .padding(.top, Design.Spacing.sm)
                .padding(.bottom, Design.Metrics.gridPadding)
                .onGeometryChange(for: Int.self) { geometry in
                    Self.columnCount(forWidth: geometry.size.width - Design.Metrics.gridPadding * 2)
                } action: { count in
                    columns = count
                }
            }
            // 点卡片以外的空白（卡缝、分节标题、底部留白）收起详情浮层；
            // 卡片自己的点按手势优先，点卡片不会触发这里
            .contentShape(Rectangle())
            .onTapGesture {
                detailPanelShown = false
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { _, inset in
                scrollTopInset = inset
            }
            .modifier(TimeBandBar(
                name: grouped && Self.usesBandBar ? currentBand(groups)?.title : nil,
                leadingInset: Design.Metrics.gridPadding
            ))
            .onChange(of: groups.map(\.band)) {
                crossedBands = []
            }
            .onChange(of: library.selectedID) { _, newID in
                guard let newID else { return }
                if suppressNextScroll {
                    suppressNextScroll = false
                } else {
                    withAnimation(Design.Motion.hover) { proxy.scrollTo(newID) }
                }
            }
        }
        .accessibilityIdentifier("wiki-item-grid")
    }

    /// 与 GridItem.adaptive 同一算法：能放下几张最小宽度的卡就几列
    static func columnCount(forWidth width: CGFloat) -> Int {
        let unit = Design.Metrics.gridCardMinWidth + Design.Metrics.gridSpacing
        return max(1, Int((width + Design.Metrics.gridSpacing) / unit))
    }

    private func bandHeader(_ band: WikiQuery.TimeBand, count: Int) -> some View {
        let threshold = scrollTopInset
        return Text(band.title)
            .font(Design.Font.listSectionHeader)
            .foregroundStyle(Design.Palette.ink)
            .padding(.top, Design.Metrics.listSectionHeaderTopPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(band.title)，\(count) 条")
            .accessibilityAddTraits(.isHeader)
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .scrollView).minY <= threshold + 1
            } action: { crossed in
                if crossed {
                    crossedBands.insert(band)
                } else {
                    crossedBands.remove(band)
                }
            }
    }

    private func currentBand(_ groups: [(band: WikiQuery.TimeBand, items: [WikiItem])]) -> WikiQuery.TimeBand? {
        groups.dropFirst().last { crossedBands.contains($0.band) }?.band ?? groups.first?.band
    }

    private func card(_ item: WikiItem) -> some View {
        WikiGridCard(
            item: item,
            localImage: item.image.map { library.root.appending(path: $0) },
            isSelected: library.selectedID == item.id,
            onOpen: { url in linkOpener.open(url) },
            onToggleStar: {
                _ = try? library.toggleStar(id: item.id)
            },
            onSelect: {
                suppressNextScroll = true
                library.selectedID = item.id
                detailPanelShown = true
            },
            onCopy: { url in linkOpener.copy(url.absoluteString) },
            onDelete: { pendingDelete = item }
        )
        .equatable()
        .id(item.id)
    }
}

// MARK: - 详情浮层开关（独立胶囊；网格模式常驻，只挂在网格工具栏这一处）

/// 没有选中项时浮层无从显示（它是「选中那一条」的详情，见 WikiSceneView.libraryGrid）：开关置灰，
/// 文案按「此刻在不在屏上」说——开关可能还停在开，只是空范围里没有东西可显示
struct DetailPanelToggleToolbar: ToolbarContent {
    @Binding var isShown: Bool
    var hasSelection = true

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        ToolbarItem(placement: .primaryAction) {
            let visible = isShown && hasSelection
            Button {
                isShown.toggle()
            } label: {
                Label(visible ? "隐藏详情" : "显示详情", systemImage: "sidebar.trailing")
            }
            .help(visible ? "隐藏详情" : "显示详情")
            .disabled(!hasSelection)
            .accessibilityIdentifier("wiki-detail-panel-toggle")
        }
    }
}

// MARK: - 列表 / 网格切换（系统分段控件，只放图标）

struct LayoutModePicker: View {
    @AppStorage("wiki.layout") private var layoutRaw = WikiLayout.list.rawValue

    var body: some View {
        Picker("显示方式", selection: $layoutRaw) {
            Label("列表", systemImage: "list.bullet").tag(WikiLayout.list.rawValue)
            Label("网格", systemImage: "square.grid.2x2").tag(WikiLayout.grid.rawValue)
        }
        .pickerStyle(.segmented)
        .labelStyle(.iconOnly)
        // 选中段用项目的琥珀，不跟系统的蓝（2026-11-29 用户：「去掉」）。只在这一处设：这个控件里没有玻璃按钮；
        // 根视图上的全局 tint 会把所有玻璃按钮染成琥珀（见 CuratorApp 主窗口那处的注释）
        .tint(Design.Palette.accent)
        .help("以列表或网格显示")
        .accessibilityIdentifier("wiki-layout-picker")
    }
}
