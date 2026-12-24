import SwiftUI

// MARK: - Design.Metrics / Palette 增补：来源目录与 B 站登录

//
// 单独成文件：Design.swift 里的 Design 枚举体量已到 lint 上限，新令牌一律放扩展，
// 数值仍然只有这一处真相源（requirements §5.1：视图层零魔法数）。

extension Design.Metrics {
    /// 顶部 tab 条（清单切换 + 刷新 + 同步 + 选择）的上下留白
    static let sourceBarVerticalPadding: CGFloat = 8
    /// 多选时卡片左上角的选择圈，与它压在封面上的投影
    static let sourceSelectionMarkSize: CGFloat = 20
    static let sourceSelectionMarkShadow: Double = 0.35
    static let sourceSelectionMarkShadowRadius: CGFloat = 2
    /// 多选时没勾中的卡片压暗到几成
    static let sourceUnpickedOpacity: Double = 0.55
    /// 底部玻璃胶囊按钮组（多选 / 结果提示）：离内容区底边的距离、按钮内边距、分隔线高度；
    /// 多选时网格底部给它让出的高度。2026-11-29 用户：「改为按钮组吧, 比之前大就行」——
    /// 比第一版大一圈（字 13 → 15pt，内边距 12×8 → 16×10）
    static let sourceBarBottomPadding: CGFloat = 20
    static let sourceBarPaddingH: CGFloat = 16
    static let sourceBarPaddingV: CGFloat = 10
    static let sourceBarDividerHeight: CGFloat = 20
    static let sourceBarClearance: CGFloat = 80
    /// 收藏进行中进度条的最大宽
    static let sourceProgressWidth: CGFloat = 160
    /// 收藏结果提示停留的秒数（与收录结果 toast 的成功档一致）
    static let sourceNoticeSeconds: Double = 2.6
    /// B 站扫码登录（原生二维码，不走 WebView）：对话框宽、二维码每个模块的像素与显示缩放、四周留白
    static let bilibiliLoginWidth: CGFloat = 360
    static let bilibiliQRCodeModulePixels: Int = 8
    static let bilibiliQRCodeScale: CGFloat = 2
    static let bilibiliQRCodePadding: CGFloat = Design.Spacing.md
    /// 取码 / 过期 / 出错时二维码位置的占位尺寸
    static let bilibiliQRCodeSize: CGFloat = 200
    /// 已扫码（等手机确认）时二维码压暗到几成
    static let bilibiliLoginScannedOpacity: Double = 0.55
    /// 轮询扫码状态的间隔（秒）：BiliTools 与接口文档示例都是 1 秒
    static let bilibiliLoginPollSeconds: Double = 1
}

extension Design.Palette.PairValues {
    /// 侧栏来源目录入口的图标色：低饱和，与「全部 / 待整理」同一明度档（取自目录色板的灰玫 / 灰青 / 灰靛三色）
    nonisolated static let scopeBilibili = Design.Palette.Pair(light: 0x86646E, dark: 0xA5838D)
    nonisolated static let scopeDia = Design.Palette.Pair(light: 0x527C77, dark: 0x719A95)
    nonisolated static let scopeGitHub = Design.Palette.Pair(light: 0x66689A, dark: 0x8587B0)
    /// 侧栏顶部「微信文章」入口的图标色（库目录钉在来源目录后面）：取目录色板的灰绿，与来源目录同一明度档
    nonisolated static let scopeWeixin = Design.Palette.Pair(light: 0x5E7B60, dark: 0x7F9A80)
}

extension Design.Palette {
    nonisolated static let scopeBilibili = PairValues.scopeBilibili.color
    nonisolated static let scopeDia = PairValues.scopeDia.color
    nonisolated static let scopeGitHub = PairValues.scopeGitHub.color
    nonisolated static let scopeWeixin = PairValues.scopeWeixin.color
    /// 多选时压在封面上的空心选择圈（任意封面上都要看得清；浅深两态同值）
    nonisolated static let sourceSelectionRing = SwiftUI.Color.white
}

extension Design.Font {
    /// 来源目录底部按钮组的文字：比页头里的按钮大一档（15pt，正文档）
    nonisolated static let sourceBarButton = SwiftUI.Font.system(size: 15, weight: .medium)
}
