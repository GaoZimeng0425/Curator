# 设计系统映射 — Curator 统一资料库（v4 → v5 演进）

> 精稿问答 Q1=B/Q4=A：五类专色方案 + 批准后并入 DESIGN.md 为 v5。本文档是 v5 的增量映射：既有令牌/组件沿用 v4 不变，只列新增与变更。

## 新增令牌：类型五色（双值动态色，浅/深双值，遵循 v4 Color.dynamic 惯例）

| 类型 | 浅色 | 深色 | 用途 |
|---|---|---|---|
| 产品 | 石墨 `#52525B` / `#A1A1AA`（复用 MAC 来源灰，不新造） | 同左 | TypeBadge 底染 |
| 技术栈 | 蓝 `#1D4ED8` / `#60A5FA` | 同左 | TypeBadge + TECH COMBO 胶囊 |
| 设计图 | 紫 `#7C3AED` / `#A78BFA` | 同左 | TypeBadge |
| 文章 | 绿 `#047857` / `#34D399` | 同左 | TypeBadge |
| 视频 | 珊瑚 `#C2410C` / `#FB923C` | 同左 | TypeBadge（与 PH 珊瑚同族不同值，避免与来源色混淆时靠图标区分） |

- 用法纪律（同 v4 来源三色）：仅 ① TypeBadge（14% 底 + 0.8pt 描边）② 组合胶囊（技术栈）③ 详情 meta 类型字段。**禁止**大面积色块；状态四色/琥珀金语义不动。
- 对比度：以上五色以 42% 尺寸 Symbol 呈现于 14% 底上，Symbol 前景用全饱和色（对底 ≥3:1，非文本 UI 组件达标）；不承担文本对比度职责。

## 新增类型图标（SF Symbols）

| 类型 | Symbol |
|---|---|
| 产品 | `square.grid.2x2` |
| 技术栈 | `chevron.left.forwardslash.chevron.right` |
| 设计图 | `photo.on.rectangle` |
| 文章 | `doc.plaintext` |
| 视频 | `play.rectangle` |

侧栏分区行、TypeBadge、筛选器共用同一 Symbol 集。

## 组件映射表（v4 既有 → v5 处置）

| v4 组件 | v5 处置 |
|---|---|
| MonogramTile | 沿用 + 叠加 TypeBadge（左上 14pt，不占状态圆点位置） |
| GalleryView 卡片网格 | 沿用（产品/技术栈/文章/视频分区与「全部」视图） |
| ProjectCard / ProjectRow | 沿用；技术栈卡片副行 = 组合摘要（`·` 连接，11 灰） |
| 详情浮层骨架（660×680） | 沿用；技术栈内容 = TECH COMBO + NOTE；文章可含正文区（RichText 渲染）；视频 = 链接 + 「在浏览器打开」 |
| EmptyState | 沿用，文案按五类实例化（「还没有设计图收藏…」） |
| 收件箱模式（队列列表 + 快照 + ⌘ 自动跳转） | **移除**（FR6.4）；ProjectListView 的非收件箱回退能力并入画廊分区 |
| 状态四色 / 来源三色 / 琥珀金 | 不变 |
| 字阶（DESIGN.md v4 §2） | 不变；新增 caption 13 semibold（瀑布流图片卡）已在 v4 列表行标题规格内 |

## 新增组件（v5 新造）

| 组件 | 说明 |
|---|---|
| TypeBadge | 方片左上类型角标（交互规格 §TypeBadge） |
| DesignMasonryGrid | 设计图瀑布流（列宽 220-280 自适应） |
| DesignImageCard | 图片即卡片（缩略图主体 + caption 条 34pt） |
| LargeImageOverlay | 大图浮层（v4 浮层骨架 + ←→ 切换） |
| CapturePanel | 快速收录面板（M4） |
| TechComboEditor | 组合胶囊清单编辑器（M3） |
| FilterBar | 工具栏筛选弹出 + 活动筛选胶囊（M1 toolbar） |
| MigrationFirstRun | 首启迁移进度/校验卡（US4.1） |
| ExtensionPopup | 扩展极简 popup（M5，扩展侧自有轻量样式，遵循同色纪律） |

## v5 并入计划（Q4=A）

本关口批准后：将「类型五色、类型图标、新组件表、收件箱移除」并入 DESIGN.md（标题升 v5，画廊主场原则不变），作为实现阶段的 UI 真相；本映射文档保留为变更溯源。
