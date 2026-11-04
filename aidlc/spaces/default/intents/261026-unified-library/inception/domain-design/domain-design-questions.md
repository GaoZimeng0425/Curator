# 领域设计问题 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [架构] 新内容库的持久化归宿？（本次最大的架构决策）

背景：报告通道停用后，五类条目需要一个应用侧持久化归宿（v0.1 条目只存在于 md 镜像，不落库）。用户状态已在 SwiftData。

A. 单一 SwiftData 库——条目与用户状态进同一个 ModelContainer（条目实体化，状态实体保留、按规范 key 关联；迁移后一条数据通道）
B. 双库并行——条目与状态各自独立 store/容器（保持 v0.1「事实与状态分离」的形态，只是事实侧从 md 换成 SwiftData）
C. JSON 文件库——条目存应用管理的 JSON 文件（延续「文件事实来源」思路，状态仍在 SwiftData）
D. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：单一 SwiftData 库——条目与用户状态同一 ModelContainer，状态按规范 key 关联）

背景：扩展（wxt）需要把页面数据送进 Curator。Curator 是本地单机应用。

A. 本地 HTTP 服务——主应用起 127.0.0.1 随机端口 + token 鉴权，扩展 fetch 提交（wxt 友好、实现简单、可同时服务分享菜单）
B. Native Messaging——Chrome 标准机制，扩展启动宿主进程转发（更「标准」但宿主进程与主应用通信仍需一条本地通道，复杂度更高）
C. URL scheme + 文件队列——扩展拉起 curator:// 收录（无需监听，但数据量大的正文/图片传递受限）
D. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：本地 HTTP 服务——127.0.0.1 随机端口 + token 鉴权，扩展 fetch 提交）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
