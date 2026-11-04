# 功能规格 — u4-gallery-ui（自包含交互规格）

> 输入：[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)、[故事 stories](../../../inception/user-stories/stories.md)（US1.1/1.4/1.6、US2.1/2.3-2.6、US3.1/3.2）、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[DESIGN.md v5](../../../../../../DESIGN.md)、[精稿映射 design-system-mapping](../../../inception/refined-mockups/design-system-mapping.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C1 查询端口、C2 submit）。UI 单元：本文件自包含（无 entities/rules 工件）；数据动作全经 C1 端口、收录经 C2 submit。

## 画面与导航结构

主窗口 = 侧栏（五类分区+全部/最近） + 工具栏（FilterBar+搜索框+排序） + 主区域（分区视图）；浮层 = 详情浮层（四类变体）、收录面板（CapturePanel）、大图浮层（设计图）、MigrationFirstRun（U6 挂）。侧栏**不含收件箱**（v5 移除，ADR-005）。

## W1. 分区浏览（US2.1 / US3.3）

1. 侧栏入口：产品/技术栈/设计图/文章/视频 五分区 + 全部 + 最近（7 天）+ **高频标签组**（top 12 可点选，AC3.3.2；标签使用频次经 C1 纯函数查询 tagCounts/topTags）。
2. 切分区 → 主区域换视图：产品/技术栈/文章/视频 = 自适应卡片网格（250-330pt）；设计图 = **网格占位**（Q2=A：U4 期与其他类一致的卡片网格+图缩略，U5 落地后按预留挂点替换瀑布流 DesignMasonryGrid）。
3. 「全部」混排：TypeBadge 类型辨识（AC2.6.1）；「最近」= capturedAt 7 天内跨类。
4. 点侧栏标签 → 跨类筛选该标签（AC3.3.1：设计图的「灵感」与同标签产品/文章一起出现——标签为跨类统一命名空间，BR1.5）。

## W2. 搜索与筛选（US3.1 / US3.2）

1. ⌘F 聚焦搜索框 → 输入即查（U1 纯函数查询，searchText 预计算；结果 200ms 内呈现，NFR1/AC3.1.1）→ 结果网格标注类型（AC3.1.2）。
2. FilterBar（工具栏筛选弹出）：类型/标签/状态/时间 四维组合 → 交集命中（AC3.2.1）；活动筛选以胶囊显示在工具栏，一键清除（AC3.2.2 空态含「清除全部筛选」）。
3. 排序：时间/标题（U1 UnifiedQuery 双排序）。

## W3. 详情浮层（US2.3 / US2.4）

1. 点卡片开浮层（≤660×680 骨架）：产品/文章（含正文 body）/视频（链接卡）变体 + 技术栈变体（TECH COMBO 胶囊清单可增删排序 + 一句话用途 + 笔记区，AC2.3.1/2.3.2——增删即时保存经 C1 update，卡片副行摘要 `·` 连接即时反映）。
2. 通用标注：状态（想试/已装/在用/放弃）/收藏/笔记，五类一致（AC2.4.1，UserStateStore 语义经 C1 mark）；画廊卡片以圆点/星标即时反映。
3. ⌘1-4 语义（实现约束）：**详情聚焦时**设状态（原收件箱自动跳下一条语义随收件箱退役）。

## W4. 收录面板 UI 侧（US1.1 / US1.6）

1. 全局 ⌘⇧C 唤起（设置可改；NFR2 300ms 内弹出+焦点输入框，AC1.1.1）→ 居中 480 宽毛玻璃面板。
2. 输入流转：粘贴 URL/拖图/名称 → 类型自动识别可改（下拉，经 C2 suggestedType/inference 结果预填，AC1.1.2）→ 可选 note/tags → Enter 提交（经 C2 submit，AC1.1.3 面板消失+分区可见）/Esc 取消（AC1.1.4 零产出）。
3. 类型=技术栈展开变体：组合胶囊区（逐个添加）+ 一句话用途（AC1.6.1，comboItems/purpose 经 C2）。
4. submit 结果呈现：existing → 内联提示跳转（AC1.3.1）；created+degradedMetadata → 降级 toast+「稍后补抓」提示（AC1.2.2，补抓动作经 C2 refetch）。

## W5. 拖拽投放（US1.4）

1. 图/链接拖到画廊区域或 Dock 图标 → 免面板直接经 C2 submit（source=imageData/url，AC1.4.1）。
2. 投放失败（不可读/损坏）→ 面板内报错说明原因、零半成品（AC1.4.3，C2 错误面呈现）。

## 状态与三态（US2.5）

- 每分区三态：空态（符号+说明+「收录第一条」CTA，AC2.5.1）/加载/错误；图片缺失占位不阻断网格+「在访达中显示库目录」（AC2.5.2）；超长名截断省略、可选字段整体隐藏（AC2.5.3）。

## 收件箱退役清单（ADR-005，Q1=A 按语义拆分）

| 退役项 | 处置 | 依据 |
|---|---|---|
| 收件箱视图/命令/入口（InboxView、审阅菜单项、⌘1-4 自动跳条语义） | 删除 | ADR-005 |
| 浏览快照语义测试（testInboxVisitListKeepsReadItems 等「进入时快照/已读行不消失」断言组） | 随视图退役删除，逐条记录理由 | ADR-005 裁决（本阶段 Q1=A） |
| 状态标记语义测试（testViewMarksTriaged/testMarkUnread 的已阅/未读/收藏/笔记写入断言） | **保留**并扩展五类（US2.4 沿用 UserStateStore 语义） | US2.4、Q1=A |

AC4.3 覆盖说明：AC4.3.1-4 由本清单整体承载（侧栏无收件箱=清单第 1 行；直进分区=W4；详情/右键打标=W3 第 3 步——本设计以**详情浮层与右键菜单**承载打标，右键菜单归 MarkBar 上下文形态；测试退役处置=清单第 2 行 + AC4.3.4 的「移除并记录清单」即本表）。工具栏「+」按钮（AC1.5.2，US1.5 备注入口在 U4 顺带）：工具栏新增「+」入口，点击唤起与 W4 相同的收录面板。
| 收件箱 badge/琥珀金该用途 | 收件箱 badge 移除；琥珀金保留于收藏星/Star/窗口 tint | DESIGN.md v5 |

## 契约接缝与增补请求（开放项）

- **C2 增补请求（owner=u2）**：补抓动作需要 `refetch(canonicalKey)` 动词——u2 功能设计 W2 已定义 CaptureService.refetch，但契约 C2 文本只列 submit。请求 C2 以 additive 方式补记 `refetch` 动词（C2 versioning 允许 additive）。增补落地前，U4 的补抓入口以「对 C2 refetch 的调用面」设计，实现随 u2 侧已有 API。
- **C3 增补请求（owner=u3）**：U4 的设计图网格占位需要缩略图、AC2.5.2 需缺图占位与「在访达中显示库目录」——图片**只读取数**（resolve 路径/thumbnail/库目录定位）需经 C3 ImageStoring 端口的只读面。请求 C3 consumers 增补 u4（只读：resolve/thumbnail/libraryLocation；写路径仍归 u2/u5）。禁止 U4 假设 u3 的目录布局。
- **C1 动词勘误**：U4 使用 C1 的 `snapshot`/`find`（查询）、`mark`（状态/收藏/笔记，UserMarkChange）、`upsert`（内容显式更新：TECH COMBO 组合/用途等条目字段，BR1.4 语义）——无自有 update 动词（此前「update」表述勘误）。

## 错误矩阵

| 失败点 | 呈现 |
|---|---|
| C1 查询/容器异常 | 分区错误态+重试 |
| C2 submit 异常 | 面板内联错误（不关面板） |
| C2 existing | 内联提示+跳转选中 |
| 图片文件缺失 | 占位符+访达入口（AC2.5.2） |
