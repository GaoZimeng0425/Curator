# 需求分析问题 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [产品] 技术文章的收录形态？

背景：范围文档留了假设「纯链接 vs 摘要+链接」待本阶段定。

A. 链接 + 标题 + 可选手写摘要（不抓正文，保持轻）
B. 链接 + 自动抓取标题/摘要（失败降级为裸链接，稍后可补）
C. 尚未明确
X. Other (please specify)

[Answer]: X（2026-10-27，Guide me 模式：用户提供了此前项目 memory-prosthetic（github.com/GaoZimeng0425/memory-prosthetic）作参考——内含 wxt 做的浏览器插件、可获取文章正文。文章正文获取复用该方案：浏览器扩展路径可抓正文，快捷面板路径为链接+联网元数据）

## Q2. [开发] 收录时允许联网抓元数据吗？

背景：v0.1 的 Curator 除头像外完全离线。收录 URL 时抓标题/favicon/站点名需要发起网络请求（本地优先纯度 vs 收录便利）。

A. 允许——收录 URL 时联网抓标题等元数据，失败则降级为裸链接
B. 不允许——纯离线收录，标题手填
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：允许联网抓取，失败降级为裸链接）

背景：v0.1 的 Curator 除头像外完全离线。收录 URL 时抓标题/favicon/站点名需要发起网络请求（本地优先纯度 vs 收录便利）。

A. 允许——收录 URL 时联网抓标题等元数据，失败则降级为裸链接
B. 不允许——纯离线收录，标题手填
C. 尚未明确
X. Other (please specify)

[Answer]:

## Q3. [产品] 收件箱审阅覆盖哪些类型？（Should 级）

背景：范围文档假设「收件箱可只覆盖产品类」。五类内容都可进收件箱待审，还是保持产品类专属？

A. 全五类进收件箱——新收录一律先过收件箱审阅
B. 仅产品类保持现有收件箱行为——其余四类收录后直接进对应分区
C. 尚未明确
X. Other (please specify)

[Answer]: X（2026-10-27，Guide me 模式：去掉收件箱——用户确认收件箱对其无用，第一版移除该审阅模式，新收录直接进对应类型分区）

## Consolidated Summary Confirmation

Does this all look correct before I generate the requirements artifact?

- Looks correct
- Request changes

[Answer]: Looks correct

## Q4. [产品] 迁移后，报告文件（三本手册 md）还是活来源吗？

背景：迁移把既有收藏带入新数据层。此后新的产品类内容走哪条通道，决定数据层形态。

A. 报告文件仍是产品类的活来源——md 继续自动进库，与手动收录共存（同 URL 归并）
B. 一次性迁移后报告归档停用——所有新内容统一走应用内收录通道
C. 尚未明确
X. Other (please specify)

[Answer]: B（2026-10-27，Guide me 模式：迁移后报告归档停用——所有新内容统一走应用内收录通道）
