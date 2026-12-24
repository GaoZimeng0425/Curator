import AppKit
import SwiftUI

// MARK: - Curator 设计令牌（颜色 / 字阶 / 间距 / 圆角 / 尺寸 / 动效的单一来源）

//
// 这里只放数值；材质与控件归属见 requirements §5.6（面）与 §5.7（控件与材质）：
// - 面：三栏不透明分层面（2026-11-26 方向 3：侧栏最深、中栏次之、详情最浅，Palette.surface*），
//   颜色全部是浅深双套动态色；强调色 = 琥珀（Palette.accent，只表示选中与星标，不铺按钮），侧栏一级目录
//   另取标识色（Palette.directoryTints）；琥珀也是品牌色（Palette.brand，与 AppIcon 同色）。
// - 控件：按钮 = 系统 Liquid Glass（Design.GlassButton，见 GlassButton.swift）；工具栏、菜单是系统玻璃；
//   分组标题 / 树行（SidebarDisclosure.swift）、勾选框、胶囊分段是自绘。
//   2026-11-28 用户裁决「app 是 liquid glass 风格」：旧的自绘按钮样式（琥珀实心 / 描边 / 静默）已删除，
//   旧方案的设计规范文档也一并删除——别再按它们出稿。
// - 密度是配置不是常量：compact / regular 统一驱动行高、行距、行内边距与侧栏节奏。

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

    // MARK: 调色板 · 冷墨四阶 + 系统强调色（浅深双套动态色）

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
            /// 三栏分层面（2026-11-26 方向 3「索引与规格」：不透明石墨三档，侧栏最深、详情最浅；浅色对应暖白三档）。
            /// 取代 11-25「三栏都铺系统 sidebar 材质」——用户在三方向里选了这一版
            static let surfaceSidebar = Pair(light: 0xEEEDEA, dark: 0x161719)
            static let surfaceList = Pair(light: 0xF6F5F3, dark: 0x1C1D20)
            static let surfaceDetail = Pair(light: 0xFCFBFA, dark: 0x212225)
            /// 实起面（输入框/代码块/浮层）
            static let raised = Pair(light: 0xFFFFFF, dark: 0x1E1F24)
            /// raised 上的 hover：浅色沉一档 / 深色亮一档
            static let raisedHover = Pair(light: 0xF1EFE9, dark: 0x2B2D36)
            /// 中栏卡片面（2026-11-25）：浮在 sidebar 材质上的一层半透明白。此前用不透明 raised——
            /// 中栏改材质后深色下卡片比所在的栏还暗（像凹坑）。深浅两档不透明度分别定：
            /// 深色 9%（离屏渲染 7 / 9 / 12% 三档比对，9% 浮起又不刺眼），浅色 86%（柔和的白卡）
            static let cardSheet = Pair(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.86, darkAlpha: 0.09)
            /// 卡片环境柔影：只在浅色下给（深色下黑影看不出，省掉一次离屏合成）
            static let cardShadow = Pair(light: 0x000000, dark: 0x000000, lightAlpha: 0.10, darkAlpha: 0)
            /// 正文里的代码块 / 行内代码底（2026-11-26）：详情栏改材质后与卡片同理——用半透明白浮在材质上，
            /// 不再用不透明 raised（深色下比所在的底还暗）
            static let codeSheet = Pair(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.72, darkAlpha: 0.06)

            /// 主字
            static let ink = Pair(light: 0x24231F, dark: 0xECEAE5)
            /// 次字
            static let inkSecondary = Pair(light: 0x5F5C56, dark: 0xA8A59E)
            /// 三级字
            static let inkTertiary = Pair(light: 0x86827B, dark: 0x83817B)

            /// 1px 结构发丝线（浅色墨基 / 深色白基）
            static let hairline = Pair(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.07)
            static let hairlineStrong = Pair(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.18, darkAlpha: 0.14)
            /// 树 guide 线
            static let guide = Pair(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.09)

            /// 状态四段：只用于详情分段与 LED，不铺大面积（浅色各加深一档）
            static let statusWants = Pair(light: 0x2F6CB3, dark: 0x65ADED)
            static let statusTried = Pair(light: 0x7C5BC7, dark: 0xBEA0EE)
            static let statusUsing = Pair(light: 0x2F9E63, dark: 0x4BC084)
            static let statusAbandoned = Pair(light: 0x7A7E88, dark: 0x989CA7)

            /// 侧栏入口图标：低饱和灰蓝 / 灰绿，和琥珀星标同一明度档，不抢正文
            static let scopeAll = Pair(light: 0x6B7F96, dark: 0x93A6BC)
            static let scopeInbox = Pair(light: 0x6E8C80, dark: 0x96B3A7)
            static let scopeWiki = Pair(light: 0x7D7096, dark: 0xA598BC)

            /// 侧栏一级目录的标识色（2026-11-25 用户裁决：对目录放开「琥珀唯一强调」）。
            /// 按一级目录在树中的次序取色，相邻两色色相拉开；不含橙 / 黄 / 红——黄留给品牌琥珀、红留给错误
            /// 2026-11-26 方向 3：整体降饱和（原先的鲜蓝鲜绿在石墨底上太跳，用户偏好低饱和）
            static let directoryTints: [Pair] = [
                Pair(light: 0x5F7190, dark: 0x7E8FAA), // 灰蓝
                Pair(light: 0x5E7B60, dark: 0x7F9A80), // 灰绿
                Pair(light: 0x7B6785, dark: 0x9A86A3), // 灰紫
                Pair(light: 0x527C77, dark: 0x719A95), // 灰青
                Pair(light: 0x86646E, dark: 0xA5838D), // 灰玫
                Pair(light: 0x66689A, dark: 0x8587B0), // 灰靛
                Pair(light: 0x8A6C57, dark: 0xA88B77), // 陶土
                Pair(light: 0x77764D, dark: 0x97966D), // 橄榄
                Pair(light: 0x616C77, dark: 0x808B95), // 石板
                Pair(light: 0x568070, dark: 0x76A08F), // 薄荷灰
            ]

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
        static let cardSheet = PairValues.cardSheet.color
        static let cardShadow = PairValues.cardShadow.color
        static let surfaceSidebar = PairValues.surfaceSidebar.color
        static let surfaceList = PairValues.surfaceList.color
        static let surfaceDetail = PairValues.surfaceDetail.color

        /// 行 hover：只改整行 tint，不加边框（原生质感=hover 降级，C3 收敛）
        static let hover = accent.opacity(0.06)
        /// 行选中：强调色 16%，全场统一铺满整行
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

        static let guide = PairValues.guide.color

        static let statusWants = PairValues.statusWants.color
        static let statusTried = PairValues.statusTried.color
        static let statusUsing = PairValues.statusUsing.color
        static let statusAbandoned = PairValues.statusAbandoned.color
        static let scopeAll = PairValues.scopeAll.color
        static let scopeInbox = PairValues.scopeInbox.color
        static let scopeWiki = PairValues.scopeWiki.color
        /// 一级目录的标识色：按次序循环取用（目录数超过色板时回头复用）
        static func directoryTint(_ index: Int) -> Color {
            let tints = PairValues.directoryTints
            return tints[((index % tints.count) + tints.count) % tints.count].color
        }

        /// 强调色 = 品牌琥珀（浅深两档，与 App 的 AccentColor 资产同一个值；数值在 Design+Accent.swift）：
        /// 只表示选中与星标，不铺按钮。2026-11-29 用户：「我们项目里，从来没有蓝色主色」——11-28 我把它改成
        /// 跟随系统强调色（本机为蓝），是把「为什么还是黄色的主题色啊」读错了（嫌的是琥珀被铺成按钮），已撤回
        static let accent = PairValues.accent.color
        /// 品牌色：与强调色同一个琥珀（CuratorMark 与 AppIcon 同色）
        static let brand = PairValues.brand.color
        static let star = accent

        static let danger = PairValues.danger.color
        static let errorText = PairValues.errorText.color
        static let errorBackground = danger.opacity(0.12)
        static let errorBorder = danger.opacity(0.55)

        /// 图片占位底（数值在 Design+LoadingImage.swift）
        static let imagePlaceholder = PairValues.imagePlaceholder.color
        /// 站点 logo 统一芯片：浅中性底保证与多数站点深色 logo 有对比
        static let logoChip = PairValues.logoChip.color
        /// 芯片上的兜底字母（深字，同芯片组件外观）
        static let logoChipInk = SwiftUI.Color(red: 0.24, green: 0.25, blue: 0.28)
    }

    // MARK: 字阶（2026-11-26：正文 5 档 11 / 12 / 13 / 15 / 20 ＋ 方向 3 的两档展示字 24 / 32，见 requirements §5.0 P3；不许再加新档）

    nonisolated enum Font {
        static let detailTitle = SwiftUI.Font.system(size: detailTitleSize, weight: .bold)
        /// 页头收起（正文滚动后）的标题字号
        static let detailTitleCompactSize: CGFloat = 15
        /// 方向 3：详情标题是展示字（32 粗、字距收紧），收起后回到 15
        static let detailTitleSize: CGFloat = 32
        /// 方向 3：中栏分节大字（「今天」「昨天」）与详情规格格的数值
        static let displayBandSize: CGFloat = 24
        static let bandHeader = SwiftUI.Font.system(size: displayBandSize, weight: .bold)
        static let specValue = SwiftUI.Font.system(size: displayBandSize, weight: .semibold).monospacedDigit()
        /// 详情面包屑 / meta / 标签 / 字段名：系统字，不用等宽
        static let detailMeta = SwiftUI.Font.system(size: 11)
        /// 详情 meta 行时长段（US5.2）：与同行 detailMeta 同 11pt，仅数字等宽——
        /// 「40:12」刷新/变宽时不推挤相邻段（评审 N-01：既有 detailMeta 无 monospacedDigit，
        /// 时长段为本族新增，非复用）
        static let metaMono = SwiftUI.Font.system(size: 11).monospacedDigit()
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
        static let sheetTitle = SwiftUI.Font.system(size: 15, weight: .semibold)
        static let toolbarTitle = SwiftUI.Font.system(size: 13, weight: .semibold)
        /// 工具栏标题的第二行（中栏：当前所在时间分节，邮件「收件箱 / 67 未读」同款）
        static let toolbarSubtitle = SwiftUI.Font.system(size: 11)
        static let rowTitle = SwiftUI.Font.system(size: 15, weight: .semibold)
        /// 中栏卡片：标题取系统正文档（同「邮件」主题行），摘要 / 脚行逐档递减；不用等宽字
        static let cardTitle = SwiftUI.Font.system(size: 13, weight: .semibold)
        static let cardSummary = SwiftUI.Font.system(size: 12)
        static let cardMeta = SwiftUI.Font.system(size: 11).monospacedDigit()
        /// 中栏吸顶日期分节标题：「备忘录」式粗体正文档
        static let listSectionHeader = SwiftUI.Font.system(size: 13, weight: .bold)
        static let rowMonogram = SwiftUI.Font.system(size: 12, weight: .semibold, design: .monospaced)
        static let star = SwiftUI.Font.system(size: 11, weight: .medium)

        static let body = SwiftUI.Font.system(size: 13)
        static let caption = SwiftUI.Font.system(size: 12)
        static let button = SwiftUI.Font.system(size: 13, weight: .medium)
        static let buttonSmall = SwiftUI.Font.system(size: 12, weight: .medium)
        /// 胶囊分段 Compact 档（页头收起态）
        static let buttonCompact = SwiftUI.Font.system(size: 11, weight: .medium)

        /// mono：计数 / 路径 / 时间 / 面包屑
        static let mono = SwiftUI.Font.system(size: 12, design: .monospaced)
        static let monoCaption = SwiftUI.Font.system(size: 11, design: .monospaced)

        /// 正文 Markdown 字阶：正文由 WebView 渲染，CSS 直取这组数值（SwiftUI.Font 不暴露字号）。
        /// 2026-11-26（§5.0 P3）：正文 15、行高 1.7；标题不另设档——h1 = 20，h2 = 15 粗，h3 及以下 = 13 粗
        static let markdownH1Size: CGFloat = 20
        static let markdownH2Size: CGFloat = 15
        static let markdownH3Size: CGFloat = 13
        static let markdownBodySize: CGFloat = 15
        static let markdownLineHeight: CGFloat = 1.7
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
        /// 详情 Markdown 正文的最大宽（只管最下面那段正文，居中；页头、规格格、字段、封面都占满详情栏）：
        /// 760 ≈ 15pt 正文一行 50 个汉字。2026-11-26 用户：「只有正文有最大宽度，而且应该居中」「亮点什么的不要改」
        static let detailMaxWidth: CGFloat = 760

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
        /// 侧栏图标：与 13pt 行文字等大（2026-11-25，原 11.5pt 比文字小一号显得单薄）
        static let sidebarIconSize: CGFloat = 13
        static let sidebarIconWidth: CGFloat = 18
        /// 侧栏图标与文字间距
        static let sidebarIconGap: CGFloat = 9
        /// 中栏卡片：上下内边距 / 行间距 / 星标角距
        static let cardVerticalPadding: CGFloat = 12
        /// 中栏卡片左右内边距（2026-11-25：随圆角加大从 12 放到 14）
        static let cardHorizontalPadding: CGFloat = 14
        static let cardInnerSpacing: CGFloat = 6
        static let cardStarInset: CGFloat = 6
        /// 卡片环境柔影（浅色）：模糊半径与下沉
        static let cardShadowRadius: CGFloat = 6
        static let cardShadowY: CGFloat = 2
        /// 工具栏底下缘的渐隐过渡高度（底色从实到无，内容滚上来时柔和地没入工具栏）
        static let toolbarBandFade: CGFloat = 14
        /// 详情页头副标题最多行数：页头固定，不能被长描述撑高
        static let detailSubtitleLineLimit = 2
        /// 吸顶日期标题上方留白：与上一节最后一张卡拉开，读得出分节
        static let listSectionHeaderTopPadding: CGFloat = 10
        /// 滚动区右缘留给滚动条的宽度：传统常显滚动条 15pt + 1pt 余量。
        /// 叠加式滚动条平时隐藏、滚动时浮现，同样按这个宽度留位（requirements §5.5 D3「滚动条永远留位」）
        static let scrollerGutter: CGFloat = 16
        /// 侧栏分组标题与首项的间距
        static let sidebarHeaderBottomGap: CGFloat = 6
        /// 目录树子层每级缩进（带文件夹图标的系统侧栏行，16 才读得出层级）
        static let treeIndentStep: CGFloat = 16
        /// guide 线相对子级缩进的偏移：0 = 与父级文字起始边平齐
        static let treeGuideOffset: CGFloat = 0
        static let treeGuideTopPadding: CGFloat = 4
        /// 侧栏子孙目录继承一级目录标识色时的不透明度（比一级目录安静一档）
        static let directoryChildTintOpacity: Double = 0.72

        /// 搜索框高度：系统常规控件 28pt 档
        static let searchFieldHeight: CGFloat = 28
        static let searchIconSize: CGFloat = 14
        static let filterRowHeight: CGFloat = 24

        static let starHitSize: CGFloat = 24
        static let monogramWidth: CGFloat = 18
        /// 卡片右上角状态 LED 色点
        static let ledSize: CGFloat = 6
        static let rowIconSize: CGFloat = 10
        static let detailTitleLineLimit = 2

        static let emptyIconSize: CGFloat = 30
        static let emptyMaxWidth: CGFloat = 340
        static let emptyMarkWidth: CGFloat = 40
        static let emptyMarkHeight: CGFloat = 32
        static let markSpacingRatio: CGFloat = 0.12

        /// 列表「无法读取资料库」横幅的高度
        static let buttonHeight: CGFloat = 34
        static let iconButtonSize: CGFloat = 30

        /// 详情页头身份块（meta / 标题 / 描述）的行距：收紧成一组
        static let detailHeaderGroupSpacing: CGFloat = 6
        /// 身份块与下方控件行（状态·标签·切换·星标）之间的距离：比身份块行距大一档，读得出是两层
        /// （2026-11-26：控件行缩成 11pt 小控件后从 18 收到 10——§5.0 P1「页头精简」）
        static let detailHeaderControlsGap: CGFloat = 10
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
        /// 引用块竖线悬挂进正文列左侧的距离（2026-11-26 §5.0 P2：引用文字与正文同一条左边缘）。
        /// 正文 WebView 两侧各外扩这么多、CSS body 再内缩回来，引用块用负外边距把竖线挂进这段空白
        static let quoteHang: CGFloat = 14
        /// 方向 3 中栏索引行：时间列宽 / 封面缩略图 / 行内边距
        /// 时间列宽 40（用户定：58 太宽不好看）。列里最长的字是钟点「14:20」与数字日期「12/31」，约 30pt；
        /// 「11月23日」这种写法放不下（被截成「11 月…」），所以日期改数字写法（见 WikiQuery.cardDateLabel）。
        /// 视图侧另加 fixedSize：万一放不下也不截断，只把这一行的标题往右推
        static let indexTimeWidth: CGFloat = 40
        static let indexThumbWidth: CGFloat = 64
        static let indexThumbHeight: CGFloat = 40
        static let indexRowPaddingV: CGFloat = 10
        /// 方向 3 详情：字段名悬挂列宽、封面最大高度、规格格内边距
        static let fieldLabelWidth: CGFloat = 84
        static let detailCoverMaxHeight: CGFloat = 300
        static let specCellPadding: CGFloat = 14
        /// 字段内容行距（15pt 正文配约 1.7 倍行高）；字段名比内容小一号，顶部下移对齐首行
        static let fieldLineSpacing: CGFloat = 7
        static let fieldLabelBaselineNudge: CGFloat = 2
        /// 侧栏目录标识竖条
        static let sidebarTintBarWidth: CGFloat = 3
        static let sidebarTintBarHeight: CGFloat = 14
        /// 自绘工具栏搜索框（2026-11-26 用户裁决弃用系统 .searchable，工具才能贴着搜索框）
        static let searchFieldWidth: CGFloat = 220
        /// 详情栏窄于这个宽度时搜索框收成放大镜按钮，点开再展开
        static let searchCollapseWidth: CGFloat = 560
        static let quoteIndent: CGFloat = 12

        static let captureHeaderSpacing: CGFloat = 6
        static let captureButtonMinWidth: CGFloat = 88
        static let captureErrorPadding: CGFloat = 8

        static let proposalRowMinHeight: CGFloat = 58
        static let proposalActionSize: CGFloat = 26
        static let proposalMonogramSize: CGFloat = 24
        static let proposalIconSize: CGFloat = 12

        static let skeletonRowCount = 6
        /// 网格形骨架的卡片数（铺满常见窗口的前两行）
        static let gridSkeletonCardCount = 8
        /// 横向滚动区左右边缘的渐隐宽度（HorizontalScrollEdgeFade）
        static let scrollEdgeFadeWidth: CGFloat = 28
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
        /// 骨架条的墨色不透明度（压在半透明白的骨架卡上）
        static let skeletonBarOpacity: Double = 0.2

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
        /// 网格的详情浮层（库的网格布局与 B 站 / Dia 目录共用）：宽度、与网格区四边的间距、阴影（浮在网格上，不改网格宽度）。
        /// 宽度 2026-11-29：420 → 480（「太窄了, 加宽一些」）→ 680（用户给了数）
        static let detailPanelWidth: CGFloat = 680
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

// MARK: - 文字链按钮（行内的一句链接，如「登录…」；实心 / 描边按钮已删，见 GlassButton.swift）

extension Design {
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
        /// 中栏卡片圆角（2026-11-25：8 → 12，去描边后圆角承担卡片的柔和度）
        static let card: CGFloat = 12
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
