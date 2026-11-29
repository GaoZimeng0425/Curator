import AppKit

// MARK: - 强调色与品牌色

//
// 单独成文件：Design.swift 里的 Design 枚举体已到 lint 上限。
// 2026-11-28 用户：「为什么还是黄色的主题色啊」——强调色此前写死琥珀，是旧方案留下的；系统强调色是蓝的，
// Curator 里走系统的控件（如侧栏「待整理」的计数）本来就是蓝的，只有写死的令牌在发黄。
// 现行口径（requirements §5.7）：强调色跟随系统；琥珀只属于品牌标记。
// 这里两个成员必须显式写 nonisolated：工程默认主线程隔离，扩展里的成员不写就会被隔离到主线程，
// 而 Design.Palette 是非隔离的枚举体（Swift 6 下在它的属性默认值里读不到主线程隔离的成员）。

extension Design.Palette.PairValues {
    /// 强调色在浅 / 深两种外观下的数值快照，只给 Markdown 正文的 CSS 用（CSS 读不到系统色，也不能实时）
    nonisolated static let accent = Design.Palette.Pair(light: systemAccentHex(dark: false), dark: systemAccentHex(dark: true))

    /// 品牌：图标里那三道胶囊的琥珀（Palette.brand，与 AppIcon 同色）。它是品牌标记，不是强调色
    nonisolated static let brand = Design.Palette.Pair(light: 0xB8860B, dark: 0xE0B34F)
}

/// 取系统强调色在某一外观下的 sRGB 数值；取不到时退回原来的琥珀值，保证有颜色可用
nonisolated func systemAccentHex(dark: Bool) -> UInt32 {
    let fallback: UInt32 = dark ? 0xE0B34F : 0xB8860B
    guard let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) else { return fallback }
    var hex = fallback
    appearance.performAsCurrentDrawingAppearance {
        guard let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) else { return }
        func channel(_ value: CGFloat) -> UInt32 {
            UInt32((value * 255).rounded())
        }
        hex = channel(color.redComponent) << 16 | channel(color.greenComponent) << 8 | channel(color.blueComponent)
    }
    return hex
}
