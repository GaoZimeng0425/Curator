# 功能规格 — u2-video-presentation

上游:需求 FR5(FR5.1-5.3)、故事 US5.1/US5.2(AC5.1.1-5.1.3/AC5.2.1-5.2.2)、精化线框 `inception/refined-mockups/{mockups,interaction-spec,design-system-mapping}.md`、契约 C1。
修订:v2(对抗评审 2026-11-19)——挂点改为新增封面成功状态披露;显隐判据统一为 durationLabel 非 nil(修 0 秒空壳);meta 行改带样式的段模型(修 monospacedDigit 落空)。

本单元纯呈现:零网络、零存储写;行为全部是「字段在场→显示,缺席→不显示」的确定性映射。

## Workflow W1: 网格卡视频呈现(US5.1)

```
卡片渲染(item: WikiItem)
  ├─ LinkPreviewImage 新增封面成功状态披露(onLoaded 回调 + 卡片侧 @State;
  │   既有结构无此回调——本单元新增,归属卡片,见 frontend-components.md)
  ├─ 图源变更(item 的 PreviewSource 变化,如 agent 补 cover)→ imageLoaded 重置 false,
  │   待新图 onLoaded 再置真(评审二轮 N-02:防角标悬挂于占位图,违 AC5.1.2)
  ├─ 封面成功 ∧ item.durationLabel != nil(即 duration > 0,含 u1 的 0/负保护)
  │     → DurationBadge(durationLabel) 显示于封面右下(inset 8pt)
  └─ 其余一切组合(占位/失败/无时长/时长≤0)→ 不显示角标(AC5.1.2,不猜时长)
```

## Workflow W2: 详情 meta 行(US5.2)

```
meta 行渲染(item)
  ├─ 段模型(带样式,非裸字符串):author 段=常规字重文本;时长段=monospacedDigit 文本
  ├─ item.author 非空 → author 段;item.durationLabel 非空 → 时长段
  ├─ 段独立缺席独立隐藏(AC5.2.1);既有 detailMeta 无 monospacedDigit——
  │   时长段为本单元新增 `Design.Typography.metaMono`(**12pt** monospacedDigit,
  │   与同行 author 段 detailMeta 12pt 同字号,仅数字渲染差异;评审二轮 N-01),
  │   不复称「既有口径」(评审 R-03)
  └─ 列表详情与网格浮层同一实现(AC5.2.2)
```

## 规则摘要

| 规则 | 一句话 | 溯源 |
|---|---|---|
| PR5.1 | 角标显示当且仅当:封面成功 ∧ durationLabel 非 nil(等价 duration>0);其余一律隐藏 | AC5.1.1/5.1.2,评审 R-02 |
| PR5.2 | 角标装饰性(accessibilityHidden);时长文字在详情 meta 行 | 交互规格 a11y |
| PR5.3 | 新样式全 token 化:durationBadge* + durationBadgeForeground(白字)+ Typography.metaMono;视图零魔法数 | FR5.3,评审 R-04 |
| PR5.4 | meta 段独立缺席独立隐藏;author/时长两段样式分立 | AC5.2.1, M3 |

## 无状态机说明

无实体生命周期;两 Workflow 为纯渲染映射。

## 契约测试钉桩面(同批交付,不执行)

- `DurationBadge.shouldShow(durationLabel: String?, imageLoaded: Bool) -> Bool`(签名与 PR5.1 判据一致——以 durationLabel 判,含 0/负 nil 保护)值驱动用例(评审 R-05);
- `metaSegments(item:) -> [MetaSegment]`(枚举段:.author(String)/.duration(String),带样式归属)缺席隐藏用例;
- durationLabel 格式已由 u1 测试覆盖,不重复。
