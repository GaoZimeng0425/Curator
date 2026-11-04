# 逻辑组件 — u5-design-gallery

> 输入：[性能设计 performance-design](performance-design.md)、[安全设计 security-design](security-design.md)、[组件 frontend-components](../functional-design/frontend-components.md)。组件清单桥接 NFR 设计与 Infrastructure Design；全部组件嵌入主应用 target。

## 组件清单

| # | 组件 | 职责 | NFR 落点 |
|---|---|---|---|
| LC-1 | MasonryLayout（纯函数枚举） | 列数/列宽计算、贪心最短列分配、列归属冻结、未知比例 4:3 默认 | NFR3.5 |
| LC-2 | BatchTagging（纯函数）+ BatchTagRunner（编排） | mergedTags 解析/并集/归一；Runner 串行逐项 find→merge→upsert，三态集合（completed/failed/pending）与停止位 | NFR4.7 |
| LC-3 | OverlaySequence（纯函数） | 快照序列邻居（前/后/n/总数） | fd W3 |
| LC-4 | DesignGalleryModel（@Observable） | 分区快照、selection: Set<canonicalKey>（跨滚动保持）、浮层态（序列+index） | fd W1-W3 |
| LC-5 | 视图层（DesignMasonryGrid/DesignImageCard/DesignSelectionBar/LargeImageOverlay） | 只排版与交互呈现；数据决策全在 LC-1..LC-4 | NFR6.3 |

## 隔离与爆炸半径

- LC-1..LC-3 纯函数零依赖（可测内核，沿 GalleryContentKit 惯例）；LC-4 只依赖 C1/C3 端口与纯函数；LC-5 只读 Model——改动半径各自封闭，视图层替换不影响决策层。
- 失败域：批量写失败域=操作条+失败集合（不扩散到网格）；图片解码失败域=单卡片占位（不阻断网格）。

## 测试边界（对齐验证设计）

| 套件 | 覆盖 |
|---|---|
| MasonryLayoutTests | 列数边界/分列贪心/冻结语义（比例修正不重排）/千条计时（NFR3.5 自动层） |
| BatchTaggingTests | 解析并集归一/Runner 三态（成功/失败/中止）/重试集合=failed∪中止后 pending（NFR4.7）/Pulse 留痕断言 |
| OverlaySequenceTests | 邻居/端点/n 总数 |
| DesignGalleryModelTests | 快照进入/选区跨滚动保持与切区清空/浮层态（fd W1-W3） |
| GalleryAccessibilityAuditTests（扩展） | 瀑布流面 audit（NFR6.3 自动层；人工 VoiceOver 走查在验收门） |
