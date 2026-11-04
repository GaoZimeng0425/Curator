# 功能设计问题 — u6-migration

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [迁移] 迁移触发时机与首启卡行为（AC4.1.1）？

背景：首启自动执行迁移（MigrationFirstRun 卡承载）。需要定触发与卡的状态面。

A. 检测即迁——首启检测到旧数据（旧 SwiftData 库或报告目录有 md）即自动迁移，卡片只显示进度与结果（校验通过自动收起；差异时展开清单+重试按钮）；无旧数据不显示卡
B. 确认后迁——首启卡先列出「检测到 N 条旧收藏」让用户点「开始迁移」，完成后同 A
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q2. [迁移] 旧 SwiftData 状态与 md 报告的合并顺序（归并结果不变 AC4.1.4）？

背景：旧数据两源——md 报告（条目事实来源，经 DailyReportParser 退役封装）+ 旧 SwiftData（状态/收藏/笔记，UserMark 挂 URLNormalizer key）。两源都可能是同 URL 归并条目的来源。

A. md 先行——md 报告全量解析建条目（沿用既有归并语义），旧 SwiftData UserMark 按 canonicalKey 逐一挂载到迁移后条目（key 兼容：ALWAYS 规则评估在案）；冲突（同 key 多条目状态）以旧 SwiftData 为准
B. SwiftData 先行——先迁用户状态再补 md 条目（状态可能悬空）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **检测即迁**：首启检测到旧数据（旧 SwiftData 或报告目录 md）即自动迁移；首启卡显进度与结果（校验通过自动收起，差异展开清单+重试）；无旧数据不显示。
- **md 先行**：md 报告全量解析建条目（沿用既有归并语义，AC4.1.4 不变），旧 SwiftData UserMark 按 canonicalKey 逐一挂载（key 兼容按 ALWAYS 规则评估）；冲突以旧状态为准。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
