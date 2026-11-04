# 交付规划问题 — Curator 统一资料库

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [交付] 一个 Bolt（一次构建交付批次）装多少？

背景：Bolt = 一次贯穿施工阶段的构建交付，结束于"能运行的东西"。现有 7 个单元；单人串行 + 每单元检查点的节奏已定（unit-major）。排序采用薄切片先行 + 价值优先（范围定义 Q3 与实践已定，不再重问）。

A. 一单元一 Bolt（7 个 Bolt，与逐单元检查点对齐，节奏最细）
B. 组合 Bolt（如 U2+U3 收录链路一个 Bolt、U4+U5 UI 一个 Bolt，共约 5 个）
C. 尚未明确
X. Other (please specify)

[Answer]: A（2026-10-27，Guide me 模式：一单元一 Bolt——7 个 Bolt，与逐单元检查点对齐）

## Consolidated Summary Confirmation

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
