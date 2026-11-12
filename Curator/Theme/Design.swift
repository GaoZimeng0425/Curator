import SwiftUI

// MARK: - Curator 设计令牌 · B 精密暗色（2026-11-06 重写）

//
// 单一来源：颜色 / 字阶 / 间距 / 圆角 / 尺寸 / 动效全部住在这里，视图层零魔法数。
// 四阶冷墨 + 琥珀唯一强调；选中态 = 整行铺色，无边框、无阴影、无左右指示条。
// 密度是配置不是常量：compact / regular 统一驱动行高、行距、行内边距与侧栏节奏。

nonisolated enum Design {
    // MARK: 密度（调密度 = 只改这一处）

    nonisolated enum Density: String, CaseIterable, Sendable {
        case compact
        case regular

        var title: String {
            switch self {
            case .compact: "紧凑"
            case .regular: "常规"
            }
        }

        /// 卡片最小高度：compact 88 / regular 104
        var cardMinHeight: CGFloat {
            switch self {
            case .compact: 88
            case .regular: 104
            }
        }

        /// 列表行左右内边距：compact 16 / regular 24
        var listRowHorizontalPadding: CGFloat {
            switch self {
            case .compact: 16
            case .regular: 24
            }
        }

        /// 列表行上下内边距：compact 8 / regular 12
        var listRowVerticalPadding: CGFloat {
            switch self {
            case .compact: 8
            case .regular: 12
            }
        }

        /// 卡片间距：compact 12 / regular 16
        var listRowSpacing: CGFloat {
            switch self {
            case .compact: 12
            case .regular: 16
            }
        }

        /// 标题与摘要/元信息之间的小间距
        var listRowInnerSpacing: CGFloat {
            switch self {
            case .compact: 2
            case .regular: 4
            }
        }

        /// 侧栏行高：compact 36 / regular 44
        var sidebarRowMinHeight: CGFloat {
            switch self {
            case .compact: 36
            case .regular: 44
            }
        }

        var sidebarRowVerticalPadding: CGFloat {
            switch self {
            case .compact: 0
            case .regular: 2
            }
        }

        /// 侧栏分组之间：compact 16 / regular 24
        var sidebarSectionGap: CGFloat {
            switch self {
            case .compact: 16
            case .regular: 24
            }
        }

        /// 侧栏左右内边距
        var sidebarHorizontalPadding: CGFloat {
            switch self {
            case .compact: 8
            case .regular: 12
            }
        }

        /// 详情/浮层内容边距
        var contentPadding: CGFloat {
            switch self {
            case .compact: 20
            case .regular: 32
            }
        }

        static func resolve(_ raw: String?) -> Density {
            raw.flatMap(Density.init(rawValue:)) ?? .regular
        }
    }

    // MARK: 调色板 · 冷墨四阶 + 琥珀锚点

    nonisolated enum Palette {
        /// 内容区背景 #101114
        static let background = SwiftUI.Color(red: 0.063, green: 0.067, blue: 0.078)
        /// 侧栏面 #14151a
        static let sidebar = SwiftUI.Color(red: 0.086, green: 0.090, blue: 0.114)
        /// 列表栏面 #17181c
        static let panel = SwiftUI.Color(red: 0.102, green: 0.106, blue: 0.129)
        /// 实起面 #1e1f24（输入框/代码块/浮层）
        static let raised = SwiftUI.Color(red: 0.133, green: 0.137, blue: 0.161)
        /// raised 上的 hover 亮一档（设置行/浮层行）
        static let raisedHover = SwiftUI.Color(red: 0.169, green: 0.173, blue: 0.200)

        /// 行 hover：只改整行 tint，不加边框
        static let hover = accent.opacity(0.06)
        /// 行选中：琥珀 16%，全场统一铺满整行
        static let selection = accent.opacity(0.16)

        /// 1px 结构发丝线
        static let hairline = SwiftUI.Color.white.opacity(0.055)
        static let hairlineStrong = SwiftUI.Color.white.opacity(0.14)
        /// 选中态不描边；该 token 仅供状态分段/焦点环等极少数描边场景
        static let focus = accent

        /// 主字 #D6D8DE
        static let ink = SwiftUI.Color(red: 0.839, green: 0.847, blue: 0.871)
        /// 次字
        static let inkSecondary = SwiftUI.Color(red: 0.710, green: 0.725, blue: 0.761)
        /// 三级字
        static let inkTertiary = SwiftUI.Color(red: 0.541, green: 0.557, blue: 0.600)

        /// 琥珀 #E0B34F——唯一强调色
        static let accent = SwiftUI.Color(red: 0.878, green: 0.702, blue: 0.310)
        /// 琥珀底上的深字
        static let accentInk = SwiftUI.Color(red: 0.10, green: 0.085, blue: 0.02)
        /// 琥珀底上的字（语义别名）
        static let badgeText = accentInk
        static let star = accent

        /// 树 guide 线
        static let guide = SwiftUI.Color.white.opacity(0.09)

        /// 状态四段：只用于详情分段与 LED，不铺大面积
        static let statusWants = SwiftUI.Color(red: 0.396, green: 0.678, blue: 0.929)
        static let statusTried = SwiftUI.Color(red: 0.745, green: 0.627, blue: 0.933)
        static let statusUsing = SwiftUI.Color(red: 0.294, green: 0.753, blue: 0.518)
        static let statusAbandoned = SwiftUI.Color(red: 0.596, green: 0.612, blue: 0.655)

        /// 危险/错误
        static let danger = SwiftUI.Color(red: 0.878, green: 0.435, blue: 0.396)
        static let errorText = SwiftUI.Color(red: 0.957, green: 0.792, blue: 0.769)
        static let errorBackground = danger.opacity(0.12)
        static let errorBorder = danger.opacity(0.55)

        /// 视频/设计图等本地图片的占位底
        static let imagePlaceholder = raised
        /// 站点 logo 统一芯片：浅中性底保证与多数站点深色 logo 有对比
        static let logoChip = SwiftUI.Color(red: 0.93, green: 0.93, blue: 0.95)
        /// 芯片上的兜底字母（深字，同芯片组件外观）
        static let logoChipInk = SwiftUI.Color(red: 0.24, green: 0.25, blue: 0.28)
    }

    // MARK: 字阶（正文 14，行标题 15 半粗，详情 28）

    nonisolated enum Font {
        static let detailTitle = SwiftUI.Font.system(size: 28, weight: .semibold)
        static let sheetTitle = SwiftUI.Font.system(size: 18, weight: .semibold)
        static let toolbarTitle = SwiftUI.Font.system(size: 13, weight: .semibold)
        /// 工具栏中央的当前条目标题（Finder 式）
        static let toolbarItemTitle = SwiftUI.Font.system(size: 16, weight: .semibold)
        static let sectionTitle = SwiftUI.Font.system(size: 14, weight: .semibold)
        static let rowTitle = SwiftUI.Font.system(size: 15, weight: .semibold)
        static let rowSummary = SwiftUI.Font.system(size: 12.5)
        static let rowMonogram = SwiftUI.Font.system(size: 12, weight: .semibold, design: .monospaced)
        static let star = SwiftUI.Font.system(size: 11, weight: .medium)
        static let sidebarRow = SwiftUI.Font.system(size: 14)
        static let sidebarCount = SwiftUI.Font.system(size: 11, design: .monospaced).monospacedDigit()

        static let body = SwiftUI.Font.system(size: 14)
        static let bodyLarge = SwiftUI.Font.system(size: 15)
        static let bodySecondary = SwiftUI.Font.system(size: 13.5)
        static let caption = SwiftUI.Font.system(size: 12)
        static let micro = SwiftUI.Font.system(size: 11, weight: .semibold)
        static let button = SwiftUI.Font.system(size: 13, weight: .medium)
        static let buttonSmall = SwiftUI.Font.system(size: 12, weight: .medium)

        /// mono：计数 / 路径 / 时间 / 面包屑
        static let mono = SwiftUI.Font.system(size: 12, design: .monospaced)
        static let monoCaption = SwiftUI.Font.system(size: 11, design: .monospaced)
        static let monoDigit = SwiftUI.Font.system(size: 12, design: .monospaced).monospacedDigit()

        /// 正文 Markdown 字阶：正文由 WebView 渲染，CSS 直取这组数值（SwiftUI.Font 不暴露字号）
        static let markdownH1Size: CGFloat = 21
        static let markdownH2Size: CGFloat = 17
        static let markdownH3Size: CGFloat = 15
        static let markdownBodySize: CGFloat = 14
        static let markdownLineHeight: CGFloat = 1.65
        static let codeSize: CGFloat = 12
        static let code = SwiftUI.Font.system(size: codeSize, design: .monospaced)
    }

    // MARK: 间距（4 基尺：4 / 8 / 12 / 16 / 24 / 32）

    nonisolated enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    // MARK: 尺寸

    nonisolated enum Metrics {
        static let sidebarMinWidth: CGFloat = 180
        static let sidebarIdealWidth: CGFloat = 204
        static let sidebarMaxWidth: CGFloat = 252
        static let listMinWidth: CGFloat = 300
        static let listIdealWidth: CGFloat = 368
        static let listMaxWidth: CGFloat = 460
        static let detailMaxWidth: CGFloat = 820

        static let hairlineWidth: CGFloat = 1
        /// 工具栏标题条目（名字+目录末段）最大宽度：超长走省略号
        static let toolbarTitleMaxWidth: CGFloat = 320
        static let statusBarHeight: CGFloat = 28
        static let statusBarHorizontalPadding: CGFloat = 12
        static let statusBarIconSize: CGFloat = 10
        static let keyCapHorizontalPadding: CGFloat = 4
        static let keyCapVerticalPadding: CGFloat = 1
        static let keyCapRadius: CGFloat = 3
        static let keyCapGap: CGFloat = 4
        static let sectionHeaderHeight: CGFloat = 22
        static let chevronSize: CGFloat = 9
        static let zeroCountOpacity: Double = 0.55
        /// 面包屑 / meta 分隔符的弱化透明度
        static let metaSeparatorOpacity: Double = 0.6

        /// 侧栏一级入口与目录首级缩进
        static let sidebarChildIndent: CGFloat = 12
        static let sidebarIconSize: CGFloat = 15
        static let sidebarIconWidth: CGFloat = 18
        /// 目录树子层每级缩进
        static let treeIndentStep: CGFloat = 12
        /// guide 线相对子级缩进的偏移：0 = 与父级文字起始边平齐
        static let treeGuideOffset: CGFloat = 0
        static let treeGuideTopPadding: CGFloat = 4

        static let searchFieldHeight: CGFloat = 36
        static let searchIconSize: CGFloat = 14
        static let filterRowHeight: CGFloat = 24

        static let starHitSize: CGFloat = 24
        static let monogramWidth: CGFloat = 18
        /// 卡片右上角状态 LED 色点
        static let ledSize: CGFloat = 6
        static let rowIconSize: CGFloat = 10
        static let rowColumnSpacing: CGFloat = 10
        static let rowTitleLineLimit = 2
        static let rowTagLimit = 2
        static let rowGridColumnCount = 4
        static let detailTitleLineLimit = 1

        static let emptyIconSize: CGFloat = 30
        static let emptyMaxWidth: CGFloat = 340
        static let emptyMarkWidth: CGFloat = 40
        static let emptyMarkHeight: CGFloat = 32
        static let markSpacingRatio: CGFloat = 0.12

        static let badgeHeight: CGFloat = 18
        static let badgeHorizontalPadding: CGFloat = 7
        static let badgeMinWidth: CGFloat = 20
        static let countMinWidth: CGFloat = 24

        static let buttonHeight: CGFloat = 34
        static let buttonHeightLarge: CGFloat = 40
        static let buttonHorizontalPadding: CGFloat = 14
        static let iconButtonSize: CGFloat = 30

        static let detailImageMaxHeight: CGFloat = 280
        static let detailHeaderSpacing: CGFloat = 14
        static let detailSectionSpacing: CGFloat = 20
        static let noteGuideWidth: CGFloat = 1

        static let toastMaxWidth: CGFloat = 380
        static let toastPaddingH: CGFloat = 14
        static let toastPaddingV: CGFloat = 10
        static let toastIconSize: CGFloat = 13
        static let toastBorderWidth: CGFloat = 1

        static let markdownBlockSpacing: CGFloat = 12
        static let markdownLineSpacing: CGFloat = 3
        static let markdownListIndent: CGFloat = 16
        static let markdownListGlyphWidth: CGFloat = 16
        static let markdownCodePadding: CGFloat = 10
        static let quoteGuideWidth: CGFloat = 1
        static let quoteIndent: CGFloat = 12

        static let settingsRowMinHeight: CGFloat = 40
        static let settingsControlWidth: CGFloat = 220
        static let settingsCodePadding: CGFloat = 10
        static let settingsCodeMinHeight: CGFloat = 44
        static let settingsButtonWidth: CGFloat = 96

        static let captureHeaderSpacing: CGFloat = 6
        static let captureButtonMinWidth: CGFloat = 88
        static let captureErrorPadding: CGFloat = 8

        static let proposalRowMinHeight: CGFloat = 58
        static let proposalActionSize: CGFloat = 26
        static let proposalMonogramSize: CGFloat = 24
        static let proposalIconSize: CGFloat = 12

        static let skeletonRowCount = 6
        static let skeletonTitleHeight: CGFloat = 13
        static let skeletonSummaryHeight: CGFloat = 9
        static let skeletonMetaHeight: CGFloat = 7
        static let skeletonTitleMaxWidth: CGFloat = 220
        static let skeletonSummaryMaxWidth: CGFloat = 300
        static let skeletonMetaMaxWidth: CGFloat = 160
        static let skeletonDateWidth: CGFloat = 32
        static let skeletonStaticOpacity: Double = 0.8
        static let skeletonLitOpacity: Double = 1
        static let skeletonDimOpacity: Double = 0.5

        static let focusRingWidth: CGFloat = 1.5
        static let statusSegmentHeight: CGFloat = 30
        static let statusSegmentPaddingH: CGFloat = 12
        static let statusFillOpacity: Double = 0.14
        static let statusStrokeOpacity: Double = 0.7
        static let noteGuideOpacity: Double = 0.55
        static let fieldPadding: CGFloat = 10
        static let editorNoteMinHeight: CGFloat = 80
        static let editorNoteMaxHeight: CGFloat = 140
        static let editorBodyMinHeight: CGFloat = 300

        static let settingsWidth: CGFloat = 580
        static let settingsHeight: CGFloat = 540
        static let sheetMinWidth: CGFloat = 520
        static let sheetMinHeight: CGFloat = 420
        static let captureWidth: CGFloat = 460
        static let captureFieldHeight: CGFloat = 44
    }
}

// MARK: - 按钮样式（主 / 次 / 静默 / 危险 icon）

extension Design {
    @MainActor
    struct PrimaryButtonStyle: ButtonStyle {
        var height: CGFloat = Metrics.buttonHeight

        func makeBody(configuration: Configuration) -> some View {
            PrimaryButtonBody(configuration: configuration, height: height)
        }
    }

    @MainActor
    private struct PrimaryButtonBody: View {
        @Environment(\.isEnabled) private var isEnabled
        let configuration: ButtonStyleConfiguration
        let height: CGFloat

        var body: some View {
            configuration.label
                .font(Font.button)
                .foregroundStyle(Palette.accentInk)
                .padding(.horizontal, Metrics.buttonHorizontalPadding)
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .fill(Palette.accent.opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.38))
                )
                .contentShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        }
    }

    @MainActor
    struct SecondaryButtonStyle: ButtonStyle {
        var height: CGFloat = Metrics.buttonHeight

        func makeBody(configuration: Configuration) -> some View {
            SecondaryButtonBody(configuration: configuration, height: height)
        }
    }

    @MainActor
    private struct SecondaryButtonBody: View {
        @Environment(\.isEnabled) private var isEnabled
        let configuration: ButtonStyleConfiguration
        let height: CGFloat

        var body: some View {
            configuration.label
                .font(Font.button)
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, Metrics.buttonHorizontalPadding)
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .fill(Palette.raised.opacity(isEnabled ? (configuration.isPressed ? 0.72 : 1) : 0.4))
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                                .stroke(Palette.hairlineStrong, lineWidth: Metrics.hairlineWidth)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        }
    }

    @MainActor
    struct QuietButtonStyle: ButtonStyle {
        var height: CGFloat = Metrics.buttonHeight

        func makeBody(configuration: Configuration) -> some View {
            QuietButtonBody(configuration: configuration, height: height)
        }
    }

    @MainActor
    private struct QuietButtonBody: View {
        @Environment(\.isEnabled) private var isEnabled
        let configuration: ButtonStyleConfiguration
        let height: CGFloat

        var body: some View {
            configuration.label
                .font(Font.button)
                .foregroundStyle(isEnabled ? Palette.inkSecondary : Palette.inkTertiary.opacity(0.5))
                .padding(.horizontal, Metrics.buttonHorizontalPadding)
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .fill(configuration.isPressed ? Palette.hover : .clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        }
    }

    @MainActor
    struct DangerIconButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Palette.danger.opacity(configuration.isPressed ? 0.68 : 1))
                .frame(width: Metrics.iconButtonSize, height: Metrics.iconButtonSize)
                .contentShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        }
    }

    @MainActor
    struct LinkButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(Font.buttonSmall)
                .foregroundStyle(Palette.accent.opacity(configuration.isPressed ? 0.7 : 1))
                .contentShape(Rectangle())
        }
    }
}

extension Design {
    // MARK: 圆角

    nonisolated enum Radius {
        static let sm: CGFloat = 4
        static let md: CGFloat = 6
        static let lg: CGFloat = 8
        static let row: CGFloat = 6
        static let card: CGFloat = 8
        static let toast: CGFloat = 8
    }

    // MARK: 动效（只允许 transform / opacity）

    nonisolated enum Motion {
        static let hover = Animation.easeOut(duration: 0.12)
        static let toast = Animation.easeOut(duration: 0.18)
        static let skeleton = Animation.easeInOut(duration: 1.6).repeatForever(autoreverses: true)
    }
}

extension EnvironmentValues {
    @Entry var designDensity: Design.Density = .regular
}
