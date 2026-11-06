> **已被 `design/requirements-20261105/requirements.md`(v7,2026-11-05)取代——§0 样式单一来源 + 密度可配的决议被 v7 §5 吸收复活;骨架/结构部分随裸骨架执行完毕;原文保留作追溯,不再据此变更。**

# Curator 设计规范 v6 — 管制台 × 骨架 v2(2026-11-03 定稿)

> **落地顺序决议(2026-11-03,用户指令)**:第一步先落**裸骨架**——删除全部自定义样式,app 表面严格等于 §1 骨架(不多一个功能面),不跑 e2e;§2 视觉语言(B 管制台)与 §0 token 层**后置**,等骨架用顺后再上。

方向 B「管制台」(Industrial/utilitarian):冷石墨中性面、结构性 1px 描边承担层级(不靠投影)、
小圆角、SF Mono 读出一切数字/URL/时间码、全大写宽距 micro 标签、LED 状态灯。
琥珀金仍是唯一强调色。结构骨架 v2 由用户逐轮裁决定稿(线稿 `design/redesign-20261102/wireframe-hybrid.html`,
高保真视觉真相 `design/redesign-20261102/direction-b/index.html`,决议全记录 spec.md v2)。

## 0. 硬性架构原则:样式单一来源 + 密度可配

- **所有样式值只准住在 `Curator/Theme/Design.swift`**(颜色/字阶/间距/圆角/描边/尺寸),与
  `design/redesign-20261102/tokens.css` v8 一一对应(§8 结构 tokens:工具栏高/状态栏高/侧栏宽/列表栏宽/行高/浮窗宽)。
- **视图层禁止出现样式魔法数**;需要变体时在 Design.swift 加具名 token。
- **密度是配置不是常量**:`Design.Density`(`compact`/`regular`)统一驱动行高、网格间距、
  垂直 padding(列表行 34px↔44px 一档),后续调密度=改一处。
- 类型五色、状态四色、来源三色、琥珀金语义沿用 v5 纪律:仅 TypeBadge 角标/胶囊/meta/状态点/详情分段,禁大面积色块。

## 1. 结构骨架 v2

- **侧栏三分组**(v5 五类分区退役):
  1. 资料库 = 全部 / 最近 7 天 / 星标 / 未打标(命名用「全部」,禁「全部藏品」)
  2. 标签 = 高频标签(带计数)+「全部标签」入口
  3. 类型 Kinds = 产品/技术栈/设计图/文章/视频(带计数)——**类型是筛选,不是分区**
- **工具栏**:搜索 / 视图分段(卡片·列表·瀑布) / 排序 / 筛选 / ＋收录 ⌘⇧C
- **详情形态随视图走**(模态 sheet 唯一形态退役):
  - 卡片/瀑布模式 = 点击条目弹**居中浮窗**(Esc/遮罩/✕ 关,不常驻占位)
  - 列表模式 = **Mail 式三栏**:紧凑列表列(图标+标题+摘要+右侧日期/状态 LED,按 本周/更远 分组)+ **固定右栏详情**(选中即显,随列表刷新)
  - 两形态共用同一详情结构:预览 / 标题 / meta / 状态四段(想试·已装·在用·放弃)/ 标签可增删 / 笔记(自动保存) / 打开↗+拷贝链接 / 键盘提示
- **卡片模式** = 多类型混排(文字卡/缩略图卡/视频卡);**瀑布** = 设计图瀑布流,详情同卡片(浮窗)
- **底部状态栏**:计数(选中 n / 总数,mono)+ 键盘提示常驻(⌘1 卡片 · ⌘2 列表 · ⌘⇧C 收录 · ⌘F 搜索)
- **仪表读出行**:列表/画廊头部一条 mono 读出(scope/status/q/sort/n),管制台的自我陈述

## 2. 视觉语言(方向 B 落地要点)

- 中性面:系统语义色为底,冷石墨倾向(浅深双态);层级靠 1px 描边与发丝线,不靠投影堆叠
- micro 标签:全大写 + 0.1em 字距 + 10-11px(LIB·资料库/TAGS·标签/KINDS·类型/STATUS/META/DETAIL)
- 数字/URL/时间码/计数:SF Mono(`monospacedDigit` 不足以表达 URL/读出行,用 mono 字体)
- LED 状态灯语义全库统一:想试蓝 / 已装紫 / 在用绿 / 放弃灰,只出现在 列表行右缘 / 状态分段选中 / 详情卡角;无孤儿色点
- 字阶下限 11px;间距 4 基尺(4/8/12/16/20/24/32);详情大标题 17px Semibold,标题下留 8-10px 呼吸
- 空态 = 指令式:「SCOPE 空 · 0 条 · 收录第一条 ⌘⇧C」+ 清除筛选 CTA(清除必须清 partition)

## 3. 交互(键盘优先)

| 键 | 行为 |
|---|---|
| ⌘1 / ⌘2 / ⌘3 | 卡片 / 列表 / 瀑布 |
| ↑↓←→ | 网格/列表内移动选中(卡片模式有选中态) |
| ↩ | 打开原链接(NSWorkspace.open,全 app 必须可用) |
| 空格 | 快速预览 |
| Esc | 关浮窗(卡片模式);清焦点 |
| ⌘⇧C | 全局唤起收录面板(热键回调须 NSApp.activate;面板自动聚焦+剪贴板 URL 预填) |
| ⌘F | 搜索聚焦 |
| ⌥↩ | 收录并继续(连续模式为实体开关,开=琥珀轨) |

- 双击卡片 = 打开原链接;右键 = 打开/拷贝/状态/标签/删除
- 笔记防丢:所有关闭路径(Esc/✕/切视图)先 commit;技术组合 chips 带排序把手

## 4. 组件变更清单(对 v5)

- 新增:`StatusBar`、`ListColumn`(Mail 列表列)、`DetailPane`(列表模式右栏)、`SidebarPartitionBar`→改为三分组侧栏、`MetricsReadout`(仪表读出行)、`Design.Density`
- 改造:`DetailOverlayView` → 双形态(浮窗槽/右栏槽共用内容)、`GalleryToolbar`(+视图分段)、`GalleryModel`(partition→filter 语义,clearAllFilters 必须清类型)
- 退役:五类分区侧栏、模态 sheet 唯一详情、「全部藏品」命名、收件箱残留提法
- 功能 P0(implementation-checklist.md,全部必落):详情打开/拷贝链接、右键打开、笔记防丢、热键 activate、收录聚焦+剪贴板预填、空分区 CTA+清除死胡同修复、字号下限 11

## 5. 依据与真相文件

- 结构与视觉真相:`design/redesign-20261102/direction-b/index.html`(交互可点,hash:#gallery/#list/#design/#capture/#insp)
- 决议与 tokens:`spec.md` v2、`tokens.css` v8、`wireframe-hybrid.html`(骨架线稿)
- 问题底账:`findings.md`(35 条)+ `implementation-checklist.md`(P0/P1/P2 映射组件)
- 竞品依据:`competitor-layouts.md` + `layout-benchmark-synthesis.md`(类型=次级筛选、Mail 三栏、多视图)
