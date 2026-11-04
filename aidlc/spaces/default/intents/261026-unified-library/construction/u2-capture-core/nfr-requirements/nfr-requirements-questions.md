# NFR 需求问题 — u2-capture-core

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [性能] 抓取超时预算口径（吸收功能设计评审 R-01）？

背景：功能设计 BR2.3 写「2s 内抓取成功」、BR2.5 写「两个 GET 各 2s 超时」——串行最坏 4s，与 Q2=A「收录永不超 2s 等待」矛盾。本阶段定稿口径。

A. 2s 总预算——fetch 步骤（HTML+favicon 两个 GET 合计）共享 2s 总预算；favicon 只用剩余预算，预算耗尽即跳过 favicon、按已得结果正常入库（收录等待上限恒为 2s，与 Q2=A 完全一致）
B. 各 2s——两个 GET 各自 2s 超时（最坏 4s，需放宽收录等待口径到 4s）
C. 尚未明确
X. Other (please specify)

[Answer]: B

## Consolidated Summary Confirmation

- **抓取超时定稿「各 2s」**：HTML 与 favicon 两个 GET 各自 2s 超时（串行最坏约 4s）；收录同步等待上限相应为 4s。本口径**取代**功能设计 BR2.3「2s 内抓取成功」与 BR2.5「各 2s」间的旧矛盾表述（功能设计文件已冻结，取代记录以本文件为准）；NFR2 单条收录 ≤1 分钟不受影响。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
