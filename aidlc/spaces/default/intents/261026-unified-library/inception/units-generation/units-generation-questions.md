# 单元生成问题 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [架构] 单元粒度？

背景：组件目录有 11 个组件、20 条故事。建议聚成 7 个实现单元（详见后续计划确认）。

A. 按建议的 7 单元（数据核心 / 收录核心 / 收录通道 / 画廊 UI / 设计图 UI / 迁移退役 / 浏览器扩展）
B. 更粗——合并为 5 个（UI 与通道并入、扩展并入收录）
C. 更细——按组件一对一拆（约 10 个）
D. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：7 单元）

背景：薄切片实践要求第一个交付单元是「能从头到尾跑通的最小版本」。数据层本身不会跑——它需要一条最小 UI 路径来验证 收→存→显→搜。

## Q2. [架构] 第一个单元（薄切片承载者）的组成？

背景：薄切片实践要求第一个交付单元是「能从头到尾跑通的最小版本」。数据层本身不会跑——它需要一条最小 UI 路径来验证 收→存→显→搜。

A. 数据核心 + 最小五类画廊薄 UI（一个临时简易网格，后续单元替换为完整 v5 界面）——端到端可运行可验收
B. 纯数据核心（不含量 UI，验收只靠测试命令）——更小但违反薄切片「可运行切片」要求
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：数据核心 + 最小五类画廊薄 UI）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
