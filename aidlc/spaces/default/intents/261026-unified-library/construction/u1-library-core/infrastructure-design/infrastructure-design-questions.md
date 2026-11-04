# 基础设施设计问题 — u1-library-core

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

> 背景：本项目无 CI、无云设施（团队规则 `team.md`）；本阶段对 library 单元只设计**本地交付流水线**（cicd-pipeline.md）。发布打包（build.sh 模式）属交付后段，本文件不重复设计。

## Q1. [流水线] 80% 行覆盖率的执行口径？

背景：team.md 记「保留 80% 行覆盖率为目标门槛」，但未明确低于 80% 时是阻塞还是仅报告。

A. 硬门槛——squash 合入前本地全量测试 + 覆盖率 ≥80%，低于则不合入（要突破需你明确豁免并留痕）
B. 报告目标——每次合入前报告覆盖率数值，低于 80% 提示但不阻塞
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q2. [流水线] 合并前本地质量门的必过项构成？（多选）

A. 全量 XCTest 测试通过（含既有 20 用例保持绿）
B. 覆盖率 ≥80%（按 Q1 口径执行）
C. SwiftFormat 校验（--lint，格式不合不入）
D. SwiftLint 静态检查（0 error；warning 可留）

[Answer]: A, B, C, D

## Consolidated Summary Confirmation

- 80% 行覆盖率是**硬门槛**：squash 合入 `main` 前本地全量测试 + 覆盖率 ≥80%，低于不合入；突破需用户明确豁免并留痕。
- 合并前本地质量门**四项全必过**：全量 XCTest 测试（含既有 20 用例保持绿）、覆盖率 ≥80%、SwiftFormat `--lint` 校验、SwiftLint 0 error（warning 可留）。
- 本阶段仅设计本地交付流水线（cicd-pipeline.md）；发布打包（build.sh 模式）属交付后段不在此设计；无 CI、无云设施。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
