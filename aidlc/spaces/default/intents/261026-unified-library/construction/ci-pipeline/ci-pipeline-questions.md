# CI Pipeline 问题 — u-全意图

> 输入：build-and-test-summary/test-results、各单元 code-summary、team.md（访谈 Q4=A 已确认无 CI）。全部关键问题已在实践访谈中裁决，无开放问题。

## Consolidated Summary Confirmation

- **CI 工具**：无（访谈 Q4=A affirmed deviation——「合并前 CI 执行」被用户确认替换为「合并前本地执行」）
- **分支策略**：单主干 trunk-based，每 Bolt squash 合入 `main`（访谈 Q1=A）
- **合并前质量门**：本地四门（全量测试+覆盖率、SwiftFormat --lint、SwiftLint 0 error）+ extension 三门（vitest+coverage / build+tsc / prettier+eslint）
- **工件仓库**：无（本地打包 DMG，Operation 阶段承载）

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
