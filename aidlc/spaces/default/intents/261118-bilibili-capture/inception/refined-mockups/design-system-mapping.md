# 设计系统映射 — bilibili-capture

## Tokens(新增,进 Design.swift)

| Token(提案名) | 值(提案) | 用途 |
|---|---|---|
| Palette.badgeScrim | Color.black.opacity(0.6) | 时长角标底、播放键底 |
| Palette.unavailableScrim | Color.black.opacity(0.4) | 不可用态压暗 |
| Radius.badge | 4(continuous) | 角标胶囊 |
| Metrics.badgePaddingH / badgePaddingV | 6 / 2 | 角标内边距 |
| Metrics.badgeInset | 8 | 角标距封面右下角 |
| Metrics.playButtonSize | 44 | 播放键直径(触达达标) |
| Metrics.playIconScale | 1.06 | 播放键 hover 放大 |
| Animation.playButtonHover | .smooth(duration: 0.15) | hover 过渡 |
| Typography | 复用 cardMeta(11pt)+ monospacedDigit | 角标/时长文字 |

命名与数值为提案;构造阶段落地时可微调,但**必须**落在 Design.swift,视图零魔法数(DESIGN.md §0)。

## Tokens(复用,零新增)

| 既有 Token | 用途 |
|---|---|
| Radius.gridCard(10)/Radius.lg(8) | 卡片/播放区圆角 |
| gridImageFadeDuration(0.2s) | 封面淡入 |
| cardTitle/cardSummary/cardMeta | 卡片文字层级 |
| focus(琥珀)/hairline | 焦点环/结构线 |
| detailPanelWidth(420)/detailPanel 动效 | 网格浮层(既有) |
| Spacing.* | 全部间距走既有尺 |

## 组件复用清单

- SiteLogoView(封面失败/无 cover 回退,既有)
- KFImage 链路(LinkPreviewImage 模式,既有)
- 次要按钮样式(「在 B 站打开」=既有打开原链动作,复用其视觉)
- 打开原链动作(LinkOpener 既有)
- 状态 LED/星标/footer(卡片既有,不动)

## 不做的事

- 不新造组件库/不引设计依赖;不改动既有卡片/详情骨架结构;不加投影(层级靠发丝线,DESIGN.md §2)。
