import SwiftUI

// MARK: - Curator 设计令牌 · B 精密暗色（2026-11-05 direction-approved）

//
// 配色锁定为深色四阶面板（bg → sidebar → panel → raised）+ 琥珀金唯一强调。
// 浅色外观本版不单独适配（v7 遗留）：App 强制 dark，见 WikiSceneView。
// 选中态全场统一 = 整行铺色（selBG），无左右指示条；组件层禁止魔法数字。

nonisolated enum Design {
    // MARK: 密度（配置，不是常量——调密度 = 改这一处）

    nonisolated enum Density: String, CaseIterable, Sendable {
        case compact
        case regular

        var title: String {
            switch self {
            case .compact: "紧凑"
            case .regular: "常规"
            }
        }

        var listRowVerticalPadding: CGFloat {
            switch self {
            case .compact: 3
            case .regular: 7
            }
        }

        var listRowMinHeight: CGFloat {
            switch self {
            case .compact: 48
            case .regular: 66
            }
        }

        var sidebarRowMinHeight: CGFloat {
            switch self {
            case .compact: 44
            case .regular: 60
            }
        }

        var sidebarRowVerticalPadding: CGFloat {
            switch self {
            case .compact: 1
            case .regular: 5
            }
        }

        static func resolve(_ raw: String?) -> Density {
            raw.flatMap(Density.init(rawValue:)) ?? .regular
        }
    }

    // MARK: 调色板 · 冷墨四阶 + 琥珀锚点（direction-approved §1/§2/§3）

    nonisolated enum Palette {
        /// 内容区背景 #101114
        static let background = SwiftUI.Color(red: 0.063, green: 0.067, blue: 0.078)
        /// 侧栏/详情附带面
        static let sidebar = SwiftUI.Color(red: 0.086, green: 0.090, blue: 0.114)
        /// 列表栏面
        static let panel = SwiftUI.Color(red: 0.102, green: 0.106, blue: 0.129)
        /// 卡片/实起面（比 panel 高一档，卡片必须读得出来）
        static let raised = SwiftUI.Color(red: 0.133, green: 0.137, blue: 0.161)
        /// hover 微浮起
        static let hover = SwiftUI.Color.white.opacity(0.04)
        /// 卡片面提亮（hover）
        static let raisedHover = SwiftUI.Color(red: 0.157, green: 0.161, blue: 0.188)

        /// 发丝线（结构分隔靠 1px 线，不靠投影）
        static let hairline = SwiftUI.Color.white.opacity(0.055)
        static let hairlineStrong = SwiftUI.Color.white.opacity(0.14)

        /// 主字 #D6D8DE
        static let ink = SwiftUI.Color(red: 0.839, green: 0.847, blue: 0.871)
        /// 次字（有暗底，亮度抬到勉强可读以上）
        static let inkSecondary = SwiftUI.Color(red: 0.710, green: 0.725, blue: 0.761)
        /// 三级字
        static let inkTertiary = SwiftUI.Color(red: 0.541, green: 0.557, blue: 0.600)

        /// 琥珀 #E0B34F——唯一自定义色相；选中态/星标/计数/角标（禁止大面积铺色）
        static let accent = SwiftUI.Color(red: 0.878, green: 0.702, blue: 0.310)
        static let star = accent
        /// 选中态整行铺色（amber 20%，全场统一；禁止左右指示条）
        static let selection = accent.opacity(0.20)
        /// 选中卡描边（amber 55%）
        static let selectionBorder = accent.opacity(0.55)
        /// 待整理缺口角标内字
        static let badgeText = SwiftUI.Color(red: 0.10, green: 0.085, blue: 0.02)

        /// 树 guide 线（1px 竖线，VS Code 大纲观感）
        static let guide = SwiftUI.Color.white.opacity(0.09)

        /// 状态四段（R2：详情分段用；v6 色相）
        static let statusWants = SwiftUI.Color(red: 0.228, green: 0.561, blue: 0.853)
        static let statusTried = SwiftUI.Color(red: 0.654, green: 0.545, blue: 0.980)
        static let statusUsing = SwiftUI.Color(red: 0.180, green: 0.659, blue: 0.420)
        static let statusAbandoned = SwiftUI.Color(red: 0.486, green: 0.502, blue: 0.545)
        /// 字母徽标兜底（中性石墨；彩色只留给真实 favicon）
        static let monogramFill = raised

        /// 删除/危险动作
        static let danger = SwiftUI.Color.red
        // 星标（琥珀金唯一落点，与 accent 同档）
    }

    // MARK: 字阶（下限 11px；mono 计数/路径；detailTitle 半粗）

    nonisolated enum Font {
        static let detailTitle = SwiftUI.Font.system(size: 25, weight: .semibold)
        static let body = SwiftUI.Font.callout
        static let caption = SwiftUI.Font.caption
        /// 计数/URL/时间/面包屑：等宽
        static let mono = SwiftUI.Font.callout.monospaced()
        static let monoCaption = SwiftUI.Font.caption2.monospaced()
        static let monoDigit = SwiftUI.Font.caption.monospacedDigit()
        /// 全大写 micro 标签（11px · 半粗）
        static let micro = SwiftUI.Font.caption.weight(.semibold)
    }

    // MARK: 间距（4 基尺：4/8/12/16/20/24）

    nonisolated enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
    }

    // MARK: 圆角

    nonisolated enum Radius {
        static let sm: CGFloat = 6
        static let md: CGFloat = 8
        static let card: CGFloat = 8
    }

    // MARK: 尺寸

    nonisolated enum Metrics {
        static let sidebarMinWidth: CGFloat = 172
        static let sidebarIdealWidth: CGFloat = 192
        static let sidebarMaxWidth: CGFloat = 240
        static let listMinWidth: CGFloat = 260
        static let listIdealWidth: CGFloat = 320
        static let listMaxWidth: CGFloat = 400
        static let detailMaxWidth: CGFloat = 900
        /// 一级锚点（资料库/目录/标签）与其子行之间的缩进
        static let sidebarChildIndent: CGFloat = 20
        /// 目录树子层每级缩进
        static let treeIndentStep: CGFloat = 12
        /// 底部状态栏高
        static let statusBarHeight: CGFloat = 26
        /// 卡片行内边距
        static let cardHorizontalPadding: CGFloat = 12
        static let cardVerticalPadding: CGFloat = 12
        static let cardSpacing: CGFloat = 6
    }
}

extension EnvironmentValues {
    @Entry var designDensity: Design.Density = .regular
}
