# 性能设计 — u5-design-gallery

> 输入：[性能需求 performance-requirements](../nfr-requirements/performance-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[组件 frontend-components](../functional-design/frontend-components.md)。ui 类型按 `produces_kinds` 产性能设计；缩略图加载沿 u4 Q1=A 口径（Kingfisher 本地 fileURL）。

## 布局与虚拟化（NFR3.5）

- **列分组懒布局**：MasonryLayout 纯函数先算列数/列宽（可用宽度÷目标列宽取整，夹 220-280pt）与各列条目分配（贪心最短列，O(n)），视图层按列喂给原生 Lazy 容器——只实例化可视区；DesignImageCard 轻量（缩略图+34pt caption，无重阴影层叠）。
- **列归属冻结**：一次分列后，缩略图比例修正只调该卡高度（动画过渡），不触发重分配；仅列数变化或快照条目集变化才全量重算——防滚动中布局级联跳变（fd W1 第 4 步）。
- **占位高度与比例来源**：C1/C3 均无持久尺寸元数据——比例唯一来源是解码结果（KFImage 图像尺寸回调）：首次进入一律 4:3 占位，解码完成后按实际尺寸修正该卡高度（列归属冻结保证修正不重排）；同图二次滚动命中缓存即知比例、零再修正。

## 缩略图与大图渐进（NFR3.5）

- 卡片缩略：C3 `thumbnailFileURL` → `KFImage(fileURL)`（沿 u4：磁盘/内存缓存、processor 按卡片尺寸降采样、异步不阻塞滚动）；缺图回落 `resolve` 原图，再缺占位符。
- 大图浮层：缩略先行呈现 → 原图（`resolve`）异步解码完成后替换；←→ 切换目标项加载期显示其缩略/占位，不阻塞切换。
- 解码全部异步；同一卡片重复滚动命中缓存（Kingfisher 默认策略，不另建缓存层）。

## 验证设计（双层，沿 u4 口径）

- **自动层**：MasonryLayoutTests——千条分列计时断言（O(n) 上界）+ 冻结语义断言（比例修正后列归属不变、仅高度变化，纯函数输出对比非视图快照）+ 列数边界（220/280 档位切换）。
- **手动层**：Debug 菜单千条样本人验帧率（无头 XCTest 测不了真实帧率）；Instruments 抽查留作诊断不入门禁。

## 错误与降级呈现

- 缺图/损坏占位不阻断网格（FR7.1 沿 u4 语义）；大图全缺→占位+访达入口；任何取数失败不白屏（呈现层降级面沿既有三态）。
