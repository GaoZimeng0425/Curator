# 粗略草图问题 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母（多选写 `A, C`），或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [设计] 五类内容在画廊里怎么组织？

背景：这是本次扩展最核心的信息架构决定。现状是"画廊主场 + 侧栏分区"（DESIGN.md v4）。

A. 统一大画廊——五类混排一个网格，用侧栏/筛选器按类型切换
B. 按类型分区——侧栏按内容类型分组，各自进入独立视图（设计图区可以有自己的布局）
C. 混合——统一画廊为主，但设计图单独一个区（图片需要瀑布流/大图浏览）
D. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-26，Guide me 模式：按类型分区——侧栏按内容类型分组，各自独立视图，设计图区可以有自己的布局）

## Q2. [设计] 设计图的卡片形态？

背景：现有卡片是"36pt 方片 + 名称 + 一句话"的文字型卡片；图片内容天然适合大缩略图。

A. 图片即卡片——缩略图为主体（类 Eagle/Pinterest），文字信息最小化
B. 统一卡片——沿用现有文字卡形态，卡片内嵌小缩略图，保持网格节奏
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：图片即卡片——缩略图为主体（类 Eagle/Pinterest），文字信息最小化）

## Q3. [设计] 快速收录的入口形态？（可多选）

背景：成功标准是"新素材分钟级收录"。候选入口：

A. 全局快捷键唤出快速收录面板（类 Spotlight，随时在任何应用里收）
B. 拖拽——拖图/拖链接到 Curator 窗口或 Dock 图标
C. 系统分享菜单 + 应用内「+」按钮
D. 尚未明确
X. Other (please specify)

[Answer]: A, B, C（2026-10-26，Guide me 模式：全局快捷键面板 + 拖拽 + 分享菜单/应用内加号，三入口全要）

## Q4. [设计] 技术栈条目的详情页重点是什么？

A. 组合清单为主——语言/框架/工具的清单 + 一句话用途 + 笔记
B. 与产品条目同构——沿用既有分节（简介/亮点/笔记等），追加"技术组合"一节
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：组合清单为主——语言/框架/工具清单 + 一句话用途 + 笔记）

## Q5. [设计] 对既有设计规范（DESIGN.md v4）的态度？

背景：DESIGN.md v4 是当前 UI 真相（画廊主场、琥珀金唯一强调色、状态四色、来源三色）。

A. 严格沿用 v4——只为新类型做最小必要扩展
B. 借机演进 v4——为五类内容新增设计语言（如类型图标、类型色、图片卡变体）
C. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-26，Guide me 模式：借机演进 v4——为五类内容新增设计语言，如类型图标、类型色、图片卡变体）

## Q6. [设计] 可访问性按什么标准？

A. 平台基线——全键盘可达 + VoiceOver 基本可用（个人工具的实用标准）
B. 严格 WCAG AA——对比度/焦点/语义全部显式达标
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-26，Guide me 模式：平台基线——全键盘可达 + VoiceOver 基本可用）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
