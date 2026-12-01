import SwiftUI

// MARK: - 空态（全应用只有一个：图标 / 标题 / 原因 / 提示 / 玻璃按钮）

//
// 2026-11-29 用户：「星标目录里空白的样式不对」（截图是网格布局下的「星标」）。此前只有中栏列表有自绘空态，网格布局的空态是
// 系统 ContentUnavailableView，是另一套：① 文案不分范围——星标空也写「这里还没有条目 / 按 ⌘⇧C 收录」；② 它在 macOS 上
// 不撑满所在栏（无窗口探针实测：给 2340×1300 只报 400×165），网格底色因此只涂中间一块，叠在上面的详情浮层也被它框住。
// 现在列表与网格都出这一个组件。空态与错误态分开：整库解析失败走各栏自己的错误态。

/// 检索无命中 / 目录空 / 标签空 / 待整理空 / 星标空 / 资料库空，各说各的；按钮见 perform(_:)。
/// 铺满所在栏，内容居中、最宽 `Design.Metrics.emptyMaxWidth`。
struct WikiEmptyState: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(QuickCaptureCenter.self) private var quickCapture
    @Environment(\.designDensity) private var density

    /// 所在栏的无障碍标识（XCUI 用）；按钮是「标识 + -action」
    var accessibilityID = "wiki-empty"

    var body: some View {
        let kind = WikiEmptyKind.current(scope: library.scope, query: library.query)
        let total = library.totalCount
        return VStack(spacing: Design.Spacing.lg) {
            Image(systemName: kind.symbol)
                .font(.system(size: Design.Metrics.emptyIconSize, weight: .light))
                .foregroundStyle(Design.Palette.inkTertiary)
            Text(kind.title)
                .font(Design.Font.rowTitle)
                .foregroundStyle(Design.Palette.ink)
                .multilineTextAlignment(.center)
            VStack(spacing: Design.Spacing.sm) {
                Text(kind.reason(total: total))
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
                Text(kind.hint(total: total))
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Design.GlassButton(LocalizedStringKey(kind.action), prominent: true) {
                perform(kind)
            }
            .accessibilityIdentifier("\(accessibilityID)-action")
        }
        .frame(maxWidth: Design.Metrics.emptyMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(density.contentPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(kind.title)。\(kind.reason(total: total))")
        .accessibilityIdentifier(accessibilityID)
    }

    /// 检索 / 目录 / 标签 → 清筛选回全部；待整理 / 星标 → 浏览全部条目；资料库空 → 收录第一条
    private func perform(_ kind: WikiEmptyKind) {
        switch kind {
        case .search, .directory, .tag:
            library.query = ""
            library.scope = .all
        case .inbox, .starred:
            library.scope = .all
        case .library:
            quickCapture.requestBegin()
        }
    }
}

// MARK: - 空态分类

enum WikiEmptyKind: Equatable {
    case search(String)
    case inbox
    case starred
    case directory(String)
    case tag(String)
    case library

    /// 此刻该出哪一种：有搜索词先说检索无命中，否则看范围
    static func current(scope: WikiQuery.Scope, query: String) -> WikiEmptyKind {
        if !query.isEmpty {
            return .search(query)
        }
        switch scope {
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
        case .source:
            // 来源目录不走这两张视图（场景层换成来源浏览器），到不了这里
            return .library
        }
    }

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
