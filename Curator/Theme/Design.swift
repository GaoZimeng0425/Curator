import SwiftUI

/// 设计规范(DESIGN.md)的代码侧 token。基础层全部用系统语义色,
/// 只有强调色、状态色、来源色三种语义色需要自定。
enum Design {
    /// 品牌强调色:琥珀金(收藏 / Star / 收件箱待办)。
    static let accent = Color.dynamic(light: 0xB45309, dark: 0xF6AD3A)
    static let starColor = Color.dynamic(light: 0xD97706, dark: 0xFBBF24)

    // 动态色每行渲染都会取用,缓存为静态存储,避免滚动时反复创建 NSColor。
    private static let wantToTryColor = Color.dynamic(light: 0x2563EB, dark: 0x7DA7F9)
    private static let installedColor = Color.dynamic(light: 0x7C3AED, dark: 0xB79BF8)
    private static let inUseColor = Color.dynamic(light: 0x059669, dark: 0x4CD99B)
    private static let droppedColor = Color.dynamic(light: 0x6B7280, dark: 0x9CA3AF)
    private static let macOSSourceColor = Color.dynamic(light: 0x475569, dark: 0x94A3B8)
    private static let androidSourceColor = Color.dynamic(light: 0x1E8E3E, dark: 0x3DDC84)
    private static let productHuntSourceColor = Color.dynamic(light: 0xE04E3E, dark: 0xFF6154)

    static func statusColor(_ status: ProjectStatus) -> Color {
        switch status {
        case .wantToTry: wantToTryColor
        case .installed: installedColor
        case .inUse: inUseColor
        case .dropped: droppedColor
        }
    }

    static func sourceColor(_ source: Source) -> Color {
        switch source {
        case .macOS: macOSSourceColor
        case .android: androidSourceColor
        case .productHunt: productHuntSourceColor
        }
    }
}

extension Color {
    /// 浅深色双值动态色。
    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark: Bool
            if appearance.bestMatch(from: [.darkAqua, .accessibilityHighContrastDarkAqua]) != nil {
                isDark = true
            } else if appearance.bestMatch(from: [.aqua, .accessibilityHighContrastAqua]) != nil {
                isDark = false
            } else {
                isDark = appearance.bestMatch(
                    from: [.vibrantDark, .accessibilityHighContrastVibrantDark]
                ) != nil
            }
            return isDark ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
