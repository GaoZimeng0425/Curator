# 前端组件规格 — u2-video-presentation(v2)

设计真相:精化线框 M1/M3、interaction-spec、design-system-mapping;本文件钉挂点与数据流(评审 R-01 修正:封面成功状态为本单元**新增**,非既有)。

## DurationBadge(新,网格卡)

| Field | Value |
|---|---|
| Component | DurationBadge |
| Description | 封面右下时长胶囊;显隐见 PR5.1 |
| Category | display |
| 宿主 | WikiGridCard 封面区 overlay |

- 输入:`durationLabel: String?`、`imageLoaded: Bool`;显隐纯函数 `shouldShow(durationLabel:imageLoaded:)`;
- 样式:`Design.Palette.durationBadgeScrim`(黑 60%)+ `durationBadgeForeground`(白,新增 token,评审 R-04)+ `cardMeta` 11pt + monospacedDigit、`Radius.durationBadge`(4)、内边距 H6/V2、`durationBadgeInset`(8);accessibilityHidden。

## LinkPreviewImage / WikiGridCard(既有,扩展——新增状态披露)

- 现状(评审 R-01 核实):LinkPreviewImage 无成功回调,KFImage resolved 为私有 @State;
- 本单元新增:`LinkPreviewImage` 增 `onLoaded: (() -> Void)?` 可选回调(成功setImage时触发一次);`WikiGridCard` 持 `@State private var imageLoaded = false` 并在回调置真,作为角标输入;失败/占位不触发;**图源变更(item 的 PreviewSource 变化)时重置 false,待新图成功再置真**(评审二轮 N-02);
- 其余卡片结构零改动;回调可选、默认 nil,既有调用点零破坏。

## WikiDetailView meta 行(既有,扩展)

- 段模型 `MetaSegment` 枚举(.author(String)/.duration(String));构造纯函数 `metaSegments(item:)`(PR5.4);
- 渲染:author 段=既有 detailMeta(12pt);时长段=新增 `Design.Typography.metaMono`(**12pt** monospacedDigit,与 author 段同字号仅数字渲染差异——评审二轮 N-01)——不复用无 monospacedDigit 的 detailMeta;
- 连接符沿既有「 · 」;列表/网格浮层同一详情页。

## Design token 新增(进 Design.swift)

Palette.durationBadgeScrim / Palette.durationBadgeForeground / Radius.durationBadge / Metrics.durationBadgePaddingH/V / Metrics.durationBadgeInset / Typography.metaMono(命名 durationBadge* 前缀,评审 R-03 裁定)。

## 键盘/无障碍

角标装饰性隐藏;时长文字信息在详情 meta 行;无新增交互件(无焦点面)。
