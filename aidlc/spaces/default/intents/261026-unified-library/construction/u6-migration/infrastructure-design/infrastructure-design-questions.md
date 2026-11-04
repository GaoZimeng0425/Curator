# 基础设施设计问题 — u6-migration

> 本阶段无新开放问题：沿用 U1 已批的本地四门流水线（适用每个 Bolt），U6 无新增基础设施面。以下为阶段摘要确认。

## Consolidated Summary Confirmation

- **沿用 U1 四门流水线不变**（全量测试/覆盖率 ≥80% 硬门槛/SwiftFormat --lint/SwiftLint 0 error）；无 CI、无云设施。
- **U6 特有内容**：单元级测试命令（合成旧库迁移套件——归并/孤儿/状态矩阵/损坏 md 全景断言）；三条 nfr-design 留开项（报告落盘载体写实、LegacyStoreReader/LegacyStateSource 并名、NFR6 委托 U4 呈现注明）+ functional-design R-08/R-09/R-10 全部列入 code-generation 计划的显式步骤。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
