# 功能设计问题 — u5-design-gallery

> 输入：[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)（U5：DesignMasonryGrid 瀑布流/DesignImageCard/LargeImageOverlay/多选批量打标签；NFR3 60fps；FR7.1 缺图占位）、[故事 stories](../../../inception/user-stories/stories.md) US2.2（AC2.2.1-2.2.4）、[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR4.2/FR1.4/FR7.1/FR7.2、NFR3）、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C1 查询/mark/upsert、C3 ImageReading 只读面——u3 已落地真实现）、DESIGN.md v5（等宽 220-280pt 不等高瀑布流/间距 12/34pt caption/多选 ⌘点选+空格/底部操作条/大图浮层走既有浮层骨架）。

## Q1. 批量打标签的写路径

AC2.2.2 多选后右键/操作条打一个标签——标签在条目上（LibraryItem.tags，C1 领域），批量写入走哪条路？

- A. 逐项经 C1 `upsert`（BR1.4 显式更新语义，tags 并集去重；选区 N 项即 N 次快速本地写；零新契约动词）（推荐——C1 现有动词足够，N≤千级本地写无感）
- B. 请求 C1 增补批量动词（如 `batchTag`，owner=u1 挂起接缝模式）——一次调用语义完整，但要跨单元增补落地
- X. Other (please specify)

[Answer]: A

## Q2. 瀑布流虚拟化与渐进加载的实现口径（NFR3 60fps / AC2.2.4）

千条+缩略图场景 60fps。SwiftUI 原生懒容器 vs 自研虚拟化：

- A. 原生懒容器（`LazyHStack`/`Grid` 按列分组：列宽自适应 220-280pt 由容器宽度/目标列宽取整；渐进=缩略图经 C3 异步解码+占位固定高度；滚动行懒实例化）（推荐——零新依赖、平台优化承接；60fps 验证靠 NFR 阶段的度量锚点兜底）
- B. 自研虚拟化布局（完全控制视口计算与复用；复杂度高，60fps 无原生兜底风险自担）
- X. Other (please specify)

[Answer]: A

## Q3. 大图浮层 ←→ 切换的序列与图源

AC2.2.3 ←→ 在同区图片间切换：

- A. 序列=进入大图时的分区快照列表（U4「浏览快照」同款语义：切换不因后台变化跳变；Esc 返回瀑布流保持原滚动位）；图源=原图（C3 resolve），加载期缩略图先行呈现（渐进）
- B. 序列=实时查询结果（后台收录新图即时进入切换序列；可能切换中跳变）
- X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **Q1=A**：批量打标签逐项经 C1 `upsert`（BR1.4 显式更新、tags 并集去重；零新契约动词）
- **Q2=A**：瀑布流用原生懒容器（列宽自适应 220-280pt 取整、滚动行懒实例化；渐进=缩略图 C3 异步解码+占位固定高度；60fps 度量锚点在 NFR 阶段兜底）
- **Q3=A**：大图 ←→ 切换=进入时分区快照序列（Esc 返回保持滚动位）；图源=原图（C3 resolve）、缩略图先行渐进呈现

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
