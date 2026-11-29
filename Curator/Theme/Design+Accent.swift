import SwiftUI

// MARK: - Design.Palette 增补：强调色与品牌色

//
// 单独成文件：Design.swift 里的 Design 枚举体量已到 lint 上限，新令牌一律放扩展，
// 数值仍然只有这一处真相源（requirements §5.1：视图层零魔法数）。
//
// 2026-11-29 用户：「我们项目里，从来没有蓝色主色」。强调色一直是品牌琥珀——与 App 的 AccentColor 资产同一个值，
// 只表示选中与星标，不铺按钮（requirements §5.0 P5、§5.6）。2026-11-28 我曾把它改成「跟随系统强调色」
// （本机系统强调色是蓝），那是把用户那句「为什么还是黄色的主题色啊」读错了（嫌的是琥珀被铺成了按钮），已撤回。

extension Design.Palette.PairValues {
    /// 强调色：琥珀，浅深两档（与 AccentColor 资产同值）；正文 CSS 用它的快照
    nonisolated static let accent = Design.Palette.Pair(light: 0xB8860B, dark: 0xE0B34F)
    /// 品牌色：与强调色同一个琥珀（CuratorMark 与 AppIcon 同色）
    nonisolated static let brand = Design.Palette.Pair(light: 0xB8860B, dark: 0xE0B34F)
}
