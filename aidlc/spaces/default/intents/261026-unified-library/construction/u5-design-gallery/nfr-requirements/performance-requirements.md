# 性能需求 — u5-design-gallery

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)。ui 类型按 `produces_kinds` 产性能需求；验证口径沿用 u4 确认的**双层**（可自动的计时/纯函数断言 + 帧率体感手动验收）。

## 性能目标（继承 inception NFR 并拆子号）

| ID | 需求 | 验证（双层口径） |
|---|---|---|
| NFR3.5 | 瀑布流滚动 60fps：千条+缩略图场景下 DesignMasonryGrid 滚动目标 60fps；缩略图渐进加载不阻塞滚动（NFR3 的瀑布流侧；网格卡片侧子项已由 u4 钉死） | 手动：Debug 菜单千条样本人验（沿 u4 口径——无头 XCTest 测不了真实帧率）；自动辅助：MasonryLayout 纯函数输出断言（比例修正后列归属与仅高度变化——视图层不做快照测试，此处指纯函数输出对比，非视图快照）+ 分列纯函数千条计时断言 |

## 资源与渲染约束

- 原生懒容器承接虚拟化（fd Q2=A）：滚动行/列懒实例化；列归属冻结（比例修正只调高度，列数/条目集变化才重算分列）。
- 缩略图异步解码不占滚动关键路径；占位高度防布局抖动（W1 第 3-4 步冻结策略）。
- 大图浮层：缩略图先行、原图异步替换（渐进）；←→ 切换不阻塞（目标项加载期显示缩略图/占位）。
- 图片加载沿用 KFImage(fileURL) 既有通道（C3 只读 URL），零新增加载框架。
