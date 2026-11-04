# 基础设施设计问题 — u2-capture-core

> 本阶段无新开放问题：U1 已定全项目本地交付流水线（四门必过、80% 硬门槛，适用每个 Bolt），U2 无新增基础设施面。以下为阶段摘要确认。

## Consolidated Summary Confirmation

- **沿用 U1 流水线不变**：Bolt 六步、四门必过（全量测试/覆盖率 ≥80% 硬门槛/SwiftFormat --lint/SwiftLint 0 error）；U2 无新基础设施、无 CI、无云设施。
- **U2 特有内容**：单元级测试命令（scoped filter、mock session 零真出网）；两条留开项（R-01 超时口径 ≈8s、R-02 degradedMetadata 命名统一）明确挂钩 code-generation 计划吸收。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
