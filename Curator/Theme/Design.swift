import AppKit
import SwiftUI

// MARK: - Curator 设计令牌 · 自绘设计 + 原生机制（2026-11-12 起）

//
// 单一来源：颜色 / 字阶 / 间距 / 圆角 / 尺寸 / 动效全部住在这里，视图层零魔法数。
// 设计语言沿用 B 方向（冷墨四阶 + 琥珀唯一强调、选中整行铺色），但按原生规矩执行：
// 颜色全部是浅深双套动态色（跟随系统外观）、窗口材质透窗、滚动指示器可见。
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

        /// 卡片最小高度：compact 72 / regular 84（13pt 标题 + 摘要 + 脚行的自然高度）
        var cardMinHeight: CGFloat {
            switch self {
            case .compact: 72
            case .regular: 84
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

        /// 卡片间距：compact 8 / regular 10
        var listRowSpacing: CGFloat {
            switch self {
            case .compact: 8
            case .regular: 10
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

    // MARK: 调色板 · 冷墨四阶 + 琥珀锚点（浅深双套动态色）

    nonisolated enum Palette {
        /// 浅深双色数值对：单一来源——SwiftUI 动态色与 Markdown 正文 CSS 同用这组值。
        /// 深色沿用冷墨系；浅色是对应的暖纸系（原生质感 = 跟随系统外观）。
        nonisolated struct Pair: Sendable {
            let light: UInt32
            let dark: UInt32
            var lightAlpha: Double = 1
            var darkAlpha: Double = 1

            /// 动态色：系统切浅/深自动取对应一侧（NSColor dynamicProvider）。
            var color: SwiftUI.Color {
                SwiftUI.Color(nsColor: NSColor(name: nil) { appearance in
                    let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    let hex = isDark ? dark : light
                    let alpha = isDark ? darkAlpha : lightAlpha
                    return NSColor(
                        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                        green: CGFloat((hex >> 8) & 0xFF) / 255,
                        blue: CGFloat(hex & 0xFF) / 255,
                        alpha: CGFloat(alpha)
                    )
                })
            }
        }

        /// 双色数值（视图 token 与 MarkdownHTML CSS 的共同来源）
        nonisolated enum PairValues {
            /// 内容区：暖纸 / 冷墨
            static let background = Pair(light: 0xF7F6F2, dark: 0x101114)
            /// 侧栏面
            static let sidebar = Pair(light: 0xEDECE7, dark: 0x14151A)
            /// 列表栏面
            static let panel = Pair(light: 0xFBFAF8, dark: 0x17181C)
            /// 实起面（输入框/代码块/浮层）
            static let raised = Pair(light: 0xFFFFFF, dark: 0x1E1F24)
            /// raised 上的 hover：浅色沉一档 / 深色亮一档
            static let raisedHover = Pair(light: 0xF1EFE9, dark: 0x2B2D36)

            /// 主字
            static let ink = Pair(light: 0x26262C, dark: 0xD6D8DE)
            /// 次字
            static let inkSecondary = Pair(light: 0x545460, dark: 0xB5B9C2)
            /// 三级字
            static let inkTertiary = Pair(light: 0x8A8A94, dark: 0x8A8E99)

            /// 1px 结构发丝线（浅色墨基 / 深色白基）
            static let hairline = Pair(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.055)
            static let hairlineStrong = Pair(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.18, darkAlpha: 0.14)
            /// 树 guide 线
            static let guide = Pair(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.09)

            /// 琥珀——唯一强调色（浅色加深一档保对比）
            static let accent = Pair(light: 0xB8860B, dark: 0xE0B34F)

            /// 状态四段：只用于详情分段与 LED，不铺大面积（浅色各加深一档）
            static let statusWants = Pair(light: 0x2F6CB3, dark: 0x65ADED)
            static let statusTried = Pair(light: 0x7C5BC7, dark: 0xBEA0EE)
            static let statusUsing = Pair(light: 0x2F9E63, dark: 0x4BC084)
            static let statusAbandoned = Pair(light: 0x7A7E88, dark: 0x989CA7)

            /// 侧栏入口图标：低饱和灰蓝 / 灰绿，和琥珀星标同一明度档，不抢正文
            static let scopeAll = Pair(light: 0x6B7F96, dark: 0x93A6BC)
            static let scopeInbox = Pair(light: 0x6E8C80, dark: 0x96B3A7)

            /// 危险/错误
            static let danger = Pair(light: 0xC0392B, dark: 0xE06F65)
            /// 错误文案（浅色=红面上的深红 / 深色=红面上的浅字）
            static let errorText = Pair(light: 0x7A1F18, dark: 0xF4CAC4)
            /// 站点 logo 统一芯片底
            static let logoChip = Pair(light: 0xECECEF, dark: 0xEDEDF2)
        }

        // 视图 token：名字不变，全部换成动态色
        static let background = PairValues.background.color
        static let sidebar = PairValues.sidebar.color
        static let panel = PairValues.panel.color
        static let raised = PairValues.raised.color
        static let raisedHover = PairValues.raisedHover.color

        /// 行 hover：只改整行 tint，不加边框（原生质感=hover 降级，C3 收敛）
        static let hover = accent.opacity(0.06)
        /// 行选中：琥珀 16%，全场统一铺满整行
        static let selection = accent.opacity(0.16)
        /// 窗口失焦时的选中色：系统「未强调选中」原生灰（Finder/Mail 同款行为）
        static let selectionInactive = SwiftUI.Color(nsColor: .unemphasizedSelectedContentBackgroundColor)

        /// 选中态不描边；该 token 仅供状态分段/焦点环等极少数描边场景
        static let focus = accent

        /// 浮层阴影（网格模式的详情浮层）
        static let floatingShadow = SwiftUI.Color.black.opacity(0.18)
        /// 胶囊分段选中滑块的浮起阴影（轻一档，槽内微浮）
        static let segmentKnobShadow = SwiftUI.Color.black.opacity(0.12)

        /// 视频时长角标底（封面上的胶囊 scrim，黑 60%；覆盖在任意封面上都要可读，
        /// 浅深两态同值）〔FR5.3 / US5.1〕
        static let durationBadgeScrim = SwiftUI.Color.black.opacity(0.6)
        /// 时长角标前景字（黑 scrim 上的白字；评审 R-04：独立 token，不借用语义不符的既有前景色）
        static let durationBadgeForeground = SwiftUI.Color.white

        /// 播放键圆底（封面中央黑 40% scrim，白 play.fill 的承底；任意封面/外观同值）
        /// 〔US4.1 / AC4.1.6，精化线框 M2 状态A〕
        static let playButtonScrim = SwiftUI.Color.black.opacity(0.4)
        /// 播放键前景图标（黑 scrim 上的白 play.fill；沿用时长角标 R-04 原则——
        /// 黑 scrim 白字独立 token，不借用语义不符的既有前景色）〔US4.1 / AC4.1.6〕
        static let playButtonForeground = SwiftUI.Color.white
        /// 不可用态封面压暗（unavailable 封面之上的黑 40% 覆盖，文案/按钮浮其上）
        /// 〔US4.1 / PR4.5，精化线框 M2 状态C〕
        static let unavailableScrim = SwiftUI.Color.black.opacity(0.4)

        /// 1px 结构发丝线（浅色墨基 / 深色白基）
        static let hairline = PairValues.hairline.color
        static let hairlineStrong = PairValues.hairlineStrong.color

        static let ink = PairValues.ink.color
        static let inkSecondary = PairValues.inkSecondary.color
        static let inkTertiary = PairValues.inkTertiary.color

        /// 琥珀——唯一强调色
        static let accent = PairValues.accent.color
        /// 琥珀底上的深字（两态通用）
        static let accentInk = SwiftUI.Color(red: 0.10, green: 0.085, blue: 0.02)
        /// 琥珀底上的字（语义别名）
        static let badgeText = accentInk
        static let star = accent

        static let guide = PairValues.guide.color

        static let statusWants = PairValues.statusWants.color
        static let statusTried = PairValues.statusTried.color
        static let statusUsing = PairValues.statusUsing.color
        static let statusAbandoned = PairValues.statusAbandoned.color
        static let scopeAll = PairValues.scopeAll.color
        static let scopeInbox = PairValues.scopeInbox.color

        static let danger = PairValues.danger.color
        static let errorText = PairValues.errorText.color
        static let errorBackground = danger.opacity(0.12)
        static let errorBorder = danger.opacity(0.55)

        /// 视频/设计图等本地图片的占位底
        static let imagePlaceholder = raised
        /// 站点 logo 统一芯片：浅中性底保证与多数站点深色 logo 有对比
        static let logoChip = PairValues.logoChip.color
        /// 芯片上的兜底字母（深字，同芯片组件外观）
        static let logoChipInk = SwiftUI.Color(red: 0.24, green: 0.25, blue: 0.28)
    }

    // MARK: 字阶（正文 14，行标题 15 半粗，详情 28）

    nonisolated enum Font {
        static let detailTitle = SwiftUI.Font.system(size: detailTitleSize, weight: .semibold)
        /// 页头收起（正文滚动后）的标题字号
        static let detailTitleCompactSize: CGFloat = 15
        static let detailTitleSize: CGFloat = 22
        /// 详情面包屑 / meta / 标签 / 字段名：系统字，不用等宽
        static let detailMeta = SwiftUI.Font.system(size: 12)
        /// 详情 meta 行时长段（US5.2）：与同行 detailMeta 同 12pt，仅数字等宽——
        /// 「40:12」刷新/变宽时不推挤相邻段（评审 N-01：既有 detailMeta 无 monospacedDigit，
        /// 时长段为本族新增，非复用）
        static let metaMono = SwiftUI.Font.system(size: 12).monospacedDigit()
        /// 页头收起态的 meta / 描述 / 标签：缩一档保文字，不删信息
        static let detailMetaCompactSize: CGFloat = 11
        static let detailMetaCompact = SwiftUI.Font.system(size: detailMetaCompactSize)
        /// 详情页头副标题（一句话描述）
        static let detailSubtitle = SwiftUI.Font.system(size: 13)
        /// 播放区不可用态文案「该视频不支持站内播放」（13pt 次要色口径：字号本档，
        /// 颜色由调用侧统一取 inkSecondary——有/无 cover 两形态同色，压暗封面上的
        /// 浅色模式可读性列检查点眼验项）〔US4.1 / PR4.5〕
        static let unavailableText = SwiftUI.Font.system(size: 13)
        /// 收录浮层的说明 / 识别 / 反馈行
        static let captureHint = SwiftUI.Font.system(size: 12)
        /// 设置页 MCP 注册命令（要贴进终端的代码，唯一保留等宽的地方，正常字号）
        static let settingsCommand = SwiftUI.Font.system(size: 12, design: .monospaced)
        /// 快捷收录面板的大号输入行（Spotlight 式）
        static let captureField = SwiftUI.Font.system(size: 20)
        static let sheetTitle = SwiftUI.Font.system(size: 18, weight: .semibold)
        static let toolbarTitle = SwiftUI.Font.system(size: 13, weight: .semibold)
        /// 工具栏标题的第二行（中栏：当前所在时间分节，邮件「收件箱 / 67 未读」同款）
        static let toolbarSubtitle = SwiftUI.Font.system(size: 11)
        /// 工具栏中央的当前条目标题（Finder 式）
        static let toolbarItemTitle = SwiftUI.Font.system(size: 16, weight: .semibold)
        static let sectionTitle = SwiftUI.Font.system(size: 14, weight: .semibold)
        static let rowTitle = SwiftUI.Font.system(size: 15, weight: .semibold)
        static let rowSummary = SwiftUI.Font.system(size: 12.5)
        /// 中栏卡片：标题取系统正文档（同「邮件」主题行），摘要 / 脚行逐档递减；不用等宽字
        static let cardTitle = SwiftUI.Font.system(size: 13, weight: .semibold)
        static let cardSummary = SwiftUI.Font.system(size: 12)
        static let cardMeta = SwiftUI.Font.system(size: 11).monospacedDigit()
        /// 中栏吸顶日期分节标题：「备忘录」式粗体正文档
        static let listSectionHeader = SwiftUI.Font.system(size: 13, weight: .bold)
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
        /// 胶囊分段 Compact 档（页头收起态）
        static let buttonCompact = SwiftUI.Font.system(size: 11, weight: .medium)

        /// mono：计数 / 路径 / 时间 / 面包屑
        static let mono = SwiftUI.Font.system(size: 12, design: .monospaced)
        static let monoCaption = SwiftUI.Font.system(size: 11, design: .monospaced)
        static let monoDigit = SwiftUI.Font.system(size: 12, design: .monospaced).monospacedDigit()

        /// 正文 Markdown 字阶：正文由 WebView 渲染，CSS 直取这组数值（SwiftUI.Font 不暴露字号）。
        /// 对齐系统正文密度（13pt 档），标题按原生标题层级递缩
        static let markdownH1Size: CGFloat = 19
        static let markdownH2Size: CGFloat = 16
        static let markdownH3Size: CGFloat = 14
        static let markdownBodySize: CGFloat = 13
        static let markdownLineHeight: CGFloat = 1.6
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
        /// 中栏工具栏段两簇的封顶宽度：之和（260）＋内缩必须留得下最窄的中栏（300）
        static let scopeTitleMaxWidth: CGFloat = 120
        static let tagMenuMaxWidth: CGFloat = 140
        /// 中栏卡片到四边的距离——上下左右同一个值（2026-11-24 用户裁决）。不取更小：本机悬浮滚动条
        /// 轨道宽 17pt，右侧取 12 会让滑块贴到卡片。系统 `.plain` List 自带 8pt 左右基础内缩
        /// （macOS 26+ 实测），卡片行只叠加上面的增量；骨架屏 / 解析失败横幅不在 List 里，直接取整值。
        static let listEdgePadding: CGFloat = Design.Spacing.lg
        static let listBaseInset: CGFloat = 8
        static let listCardLeading: CGFloat = listEdgePadding - listBaseInset
        static let listCardTrailing: CGFloat = listEdgePadding - listBaseInset

        /// 标题块的额外左内缩＝卡片左缘 − 4：无背景的文字工具栏条目起点在中栏左缘 +4
        /// （macOS 26+ 复刻探针实测），补上后标题文字与卡片左缘重合；行内分节标题同理取 listCardLeading。
        static var scopeTitleLeadingInset: CGFloat {
            listEdgePadding - 4
        }

        static let statusBarHeight: CGFloat = 28
        static let statusBarHorizontalPadding: CGFloat = 12
        static let statusBarIconSize: CGFloat = 10
        static let keyCapHorizontalPadding: CGFloat = 4
        static let keyCapVerticalPadding: CGFloat = 1
        static let keyCapRadius: CGFloat = 3
        static let keyCapGap: CGFloat = 4
        static let sectionHeaderHeight: CGFloat = 22
        static let chevronSize: CGFloat = 9
        /// 侧栏目录行悬停箭头的命中区
        static let chevronHitSize: CGFloat = 16
        static let zeroCountOpacity: Double = 0.55
        /// 面包屑 / meta 分隔符的弱化透明度
        static let metaSeparatorOpacity: Double = 0.6

        /// 侧栏一级入口与目录首级缩进
        static let sidebarChildIndent: CGFloat = 12
        static let sidebarIconSize: CGFloat = 11.5
        static let sidebarIconWidth: CGFloat = 16
        /// 侧栏图标与文字间距
        static let sidebarIconGap: CGFloat = 9
        /// 中栏卡片：上下内边距 / 行间距 / 星标角距
        static let cardVerticalPadding: CGFloat = 10
        static let cardInnerSpacing: CGFloat = 5
        static let cardStarInset: CGFloat = 6
        /// 详情页头副标题最多行数：页头固定，不能被长描述撑高
        static let detailSubtitleLineLimit = 2
        /// 吸顶日期标题上方留白：与上一节最后一张卡拉开，读得出分节
        static let listSectionHeaderTopPadding: CGFloat = 10
        /// 滚动区右缘留给滚动条的宽度：传统常显滚动条 15pt + 1pt 余量。
        /// 叠加式滚动条平时隐藏、滚动时浮现，同样按这个宽度留位（DESIGN.md「滚动条永远留位」）
        static let scrollerGutter: CGFloat = 16
        /// 侧栏分组标题与首项的间距
        static let sidebarHeaderBottomGap: CGFloat = 6
        /// 目录树子层每级缩进（带文件夹图标的系统侧栏行，16 才读得出层级）
        static let treeIndentStep: CGFloat = 16
        /// guide 线相对子级缩进的偏移：0 = 与父级文字起始边平齐
        static let treeGuideOffset: CGFloat = 0
        static let treeGuideTopPadding: CGFloat = 4

        /// 搜索框高度：系统常规控件 28pt 档
        static let searchFieldHeight: CGFloat = 28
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
        /// 收录浮层输入框左侧图标（链接 / 文字）
        static let captureIconSize: CGFloat = 18
        static let captureIconWidth: CGFloat = 22
        /// 快捷收录玻璃面板：宽度、左右内边距、顶边位于屏幕可见区上沿下方的比例
        static let capturePanelWidth: CGFloat = 600
        /// 面板输入行固定高度（20pt 字号的一行，聚焦前后不变）
        static let captureFieldLineHeight: CGFloat = 28
        static let capturePanelPadding: CGFloat = 18
        static let capturePanelTopRatio: CGFloat = 0.22
        /// 收录结果 toast：垂直中心位于屏幕可见区下沿上方的比例（2026-11-21 用户裁决 ≈20%）
        static let toastBottomRatio: CGFloat = 0.2
        /// 页头收起后两行（面包屑 / 标题行）的行距
        static let detailHeaderSpacingCompact: CGFloat = 4
        /// 正文滚过这个距离页头收起；回到顶部（< detailHeaderExpandOffset）才展开——中间留滞回，防抖动
        static let detailHeaderCollapseOffset: CGFloat = 24
        static let detailHeaderExpandOffset: CGFloat = 1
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
        static let statusFillOpacity: Double = 0.14
        /// 自绘胶囊分段（状态四段 / 正文·原文）：槽高、每段水平内边距、滑块与槽的间隙；
        /// Compact 档供页头收起态（整体压一档，标题行不被胶囊撑高）
        static let capsuleSegmentHeight: CGFloat = 26
        static let capsuleSegmentHeightCompact: CGFloat = 22
        static let capsuleSegmentPaddingH: CGFloat = 12
        static let capsuleSegmentPaddingHCompact: CGFloat = 10
        static let capsuleSegmentKnobInset: CGFloat = 3
        static let capsuleSegmentKnobInsetCompact: CGFloat = 2
        /// 状态分段旁「清除」小图标的命中区
        static let capsuleSegmentClearHit: CGFloat = 20
        /// 胶囊分段滑块浮起阴影
        static let segmentKnobShadowRadius: CGFloat = 2
        static let segmentKnobShadowY: CGFloat = 1
        static let noteGuideOpacity: Double = 0.55
        static let fieldPadding: CGFloat = 10
        static let editorNoteMinHeight: CGFloat = 80
        static let editorNoteMaxHeight: CGFloat = 140
        static let editorBodyMinHeight: CGFloat = 300

        /// 设置窗口（「系统设置」式左右布局）：侧栏宽、窗口最小尺寸
        static let settingsSidebarWidth: CGFloat = 180
        /// 网格卡片：自适应列宽范围、卡间距、四周边距（≥ scrollerGutter）、预览图宽高比（og 图标准 1200×630）
        static let gridCardMinWidth: CGFloat = 220
        static let gridCardMaxWidth: CGFloat = 340
        static let gridSpacing: CGFloat = 16
        static let gridPadding: CGFloat = 20
        static let gridImageAspect: CGFloat = 1.91
        static let gridPlaceholderLogoSize: CGFloat = 32
        /// 网格预览图加载完成的淡入时长（秒）
        static let gridImageFadeDuration: TimeInterval = 0.2
        /// 视频时长角标（US5.1）：胶囊水平/垂直内边距、距封面右下角的内缩
        static let durationBadgePaddingH: CGFloat = 6
        static let durationBadgePaddingV: CGFloat = 2
        static let durationBadgeInset: CGFloat = 8

        // MARK: 播放区（u3 内嵌播放器，US4.1）

        /// 播放区宽高比 16:9（W1「cover 态 16:9」；封面与播放器原位替换共用同一比例）
        static let playAreaAspect: CGFloat = 16.0 / 9.0
        /// 播放键直径 44pt（触达达标；AC4.1.6 / NFR5，精化线框 M2 状态A）
        static let playButtonSize: CGFloat = 44
        /// 播放键 hover 放大系数（M2 状态A：scale 1.06）
        static let playIconScale: CGFloat = 1.06
        /// 封面加载失败退站点图标的尺寸（与网格占位 logo 同 32 档；M2 状态A「失败退站点图标」）
        static let playAreaLogoSize: CGFloat = 32
        static let gridFooterLogoSize: CGFloat = 14
        /// 网格模式的详情浮层：宽度、与网格区四边的间距、阴影（浮在网格上，不改网格宽度）
        static let detailPanelWidth: CGFloat = 420
        static let detailPanelInset: CGFloat = 10
        static let detailPanelShadowRadius: CGFloat = 16
        static let detailPanelShadowY: CGFloat = 4
        static let settingsMinWidth: CGFloat = 680
        static let settingsMinHeight: CGFloat = 440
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
        /// 快捷收录玻璃面板
        static let capturePanel: CGFloat = 22
        /// 网格卡片（图片顶边随卡片圆角裁切）
        static let gridCard: CGFloat = 10
        /// 网格模式的详情浮层
        static let detailPanel: CGFloat = 12
        /// 视频时长角标胶囊（US5.1）
        static let durationBadge: CGFloat = 4
    }

    // MARK: 动效（只允许 transform / opacity）

    nonisolated enum Motion {
        static let hover = Animation.easeOut(duration: 0.12)
        /// 胶囊分段选中滑块的滑移
        static let capsuleSegment = Animation.smooth(duration: 0.18)
        /// 播放键 hover 缩放（M2 状态A：smooth ≤0.2s 取 0.15；只动 scale）
        static let playButtonHover = Animation.smooth(duration: 0.15)
        /// 详情页头收起 / 展开
        static let headerCollapse = Animation.smooth(duration: 0.28)
        static let toast = Animation.easeOut(duration: 0.18)
        /// 网格模式的详情浮层滑入 / 滑出
        static let detailPanel = Animation.smooth(duration: 0.22)
        static let skeleton = Animation.easeInOut(duration: 1.6).repeatForever(autoreverses: true)
    }
}

extension EnvironmentValues {
    @Entry var designDensity: Design.Density = .regular
}
