# 交互规格 — Curator 统一资料库

> 输入：[mockups.md](mockups.md)、[用户故事](../user-stories/stories.md)。组件级规格用 `.claude/knowledge/aidlc-design-agent/component-spec-template.md` 的表格形态；交互模式沿用 DESIGN.md v4 既有惯例，仅列新增/变更。

## 快速收录面板（CapturePanel）

| Field | Value |
|---|---|
| Component | CapturePanel |
| Description | 全局快捷键唤起的类 Spotlight 收录面板（M4） |
| Category | input |

### States

| State | Description | Trigger |
|---|---|---|
| default | 输入框空、类型下拉显示「待识别」灰字 | 唤起 |
| recognized | 粘贴/输入后类型自动预填（角标高亮） | 输入变化（防抖 150ms） |
| submitting | Capture 按钮 spinner，输入锁定 | 点击 Capture / Enter |
| duplicate | 输入框下方内联提示「已存在 → 查看」 | URL 命中既有条目 |
| degraded | 收录成功 + toast「元数据稍后补」 | 元数据抓取失败 |
| error | 输入框红描边 + 一行原因（如「图片不可读」），已输入内容保留 | 收录失败 |

### Keyboard

| 键 | 行为 |
|---|---|
| 全局 ⌘⇧C | 唤起（任何应用，设置可改键） |
| Esc | 关闭（无确认；未收录内容不保留） |
| Enter | 触发 Capture |
| Tab | 输入框 → 类型下拉 → note → tags 顺序 |

无鼠标路径依赖；VoiceOver：面板为 dialog role，焦点初始落输入框。

## 类型角标（TypeBadge）

| Field | Value |
|---|---|
| Component | TypeBadge（新） |
| Description | 方片左上角 14pt 类型标识（M1） |
| Category | display |

- 规格：14×14 圆角 4；类型色 14% 底 + 0.8pt 同色描边 + 42% 尺寸 SF Symbol（8pt）；不遮挡方片字母（左上角贴边，状态圆点仍在右下）。
- 键盘/VoiceOver：装饰性标识，不聚焦；类型语义由卡片 accessibilityLabel 承载（「技术栈：名称」）。

## 瀑布流（DesignMasonryGrid）

| Field | Value |
|---|---|
| Component | DesignMasonryGrid |
| Description | 设计图分区瀑布流网格（M2） |
| Category | layout |

### States / 行为

| 行为 | 规格 |
|---|---|
| 布局 | 列宽 220-280pt 自适应，间距 12；图片 progressive（低清占位 → 全图） |
| 单击 | 打开大图浮层（LargeImageOverlay） |
| ⌘点选 | 进入多选；底部浮出操作条（标签 / 清除 / 取消） |
| 拖入 | 窗口任意位置接受图片文件拖入 → 免面板直接收录（高亮投放区整窗描边） |
| 键盘 | ↑↓←→ 在卡片间移动焦点（琥珀 focus ring）；空格 = 多选切换；Return = 大图 |
| 滚动 | 目标 60fps（NFR3）；千条量级虚拟化（LazyVGrid 惰性加载） |

## 大图浮层（LargeImageOverlay）

- 骨架复用 v4 浮层：居中、16 圆角、投影、遮罩点击关闭、Esc 关闭；内容 = 大图（fit，≤660×680）+ caption 条（名称/标签胶囊/「在访达中显示」「打开原文件」）。
- ←→ 在同区图片间切换（循环）；焦点陷阱在浮层内；关闭后焦点回瀑布流原卡片。

## 组合清单（TechComboEditor，技术栈详情内）

- 胶囊：类型色 14% 底 + 描边；`+` 新增（内联 120pt 输入，Enter 确认）；点已选胶囊弹删除/排序菜单；变更即时保存（无防抖，单条操作原子）。
- 卡片副行摘要 = 胶囊名以 `·` 连接、溢出截断。

## 扩展 popup（ExtensionPopup，M5）

| State | Description |
|---|---|
| ready | 标题 + favicon + 自动类型 + Capture 可点 |
| capturing | spinner ≤2s |
| success | 按钮 ✓，1s 后自动关 |
| unreachable | 整卡失败态「Curator 未运行」+ 重试（不排队不静默丢） |

## 全局交互模式（新增/变更汇总）

| 模式 | 规格 | 来源 |
|---|---|---|
| 收录三入口汇聚 | 面板（快捷键/+ 按钮）、拖拽（免面板直收）、分享菜单（后台收录 + 成功通知） | 草图 Q3 |
| 打标路径（收件箱移除后） | 详情面板分段控件 + 右键菜单；⌘1-4 仅在详情浮层聚焦时生效（语义：设状态，无自动跳转） | FR6.4 |
| 分享菜单收录 | Share Extension 目标；主应用未运行时启动它并在启动完成后落库 | US1.5 |
| 搜索 | ⌘F 聚焦搜索框（既有）；跨五类；即时防抖 150ms | US3.1 |
| 筛选 | 工具栏 filter 弹出（类型/标签/时间/状态四组，单选/多选混合），活动筛选以胶囊显示在工具栏、点 × 清除单个、「清除全部」一键 | US3.2 |

## 迁移首启（MigrationFirstRun，US4.1）

- 首启检测旧数据 → 迁移进度卡（居中浮层：进度条 + 当前步骤）→ 校验结果：成功 = 单行摘要（N 条已就位）；不一致 = 差异清单（数量/状态分布逐行比对表）+「重试迁移」。
- 原则：迁移永不删原文件；失败可安全重试（幂等）。
