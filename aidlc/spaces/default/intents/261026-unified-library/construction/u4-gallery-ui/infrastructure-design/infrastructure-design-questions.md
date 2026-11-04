# 基础设施设计问题 — u4-gallery-ui

> 本阶段无新开放问题：沿用 U1 已批的本地四门流水线（适用每个 Bolt），U4 无新增基础设施面。以下为阶段摘要确认。

## Consolidated Summary Confirmation

- **沿用 U1 四门流水线不变**（全量测试/覆盖率 ≥80% 硬门槛/SwiftFormat --lint/SwiftLint 0 error）；无 CI、无云设施。
- **U4 特有内容**：单元级测试命令（Model 计时断言 + accessibility audit 用例）；体感验收清单（帧率/VoiceOver 走查）作为 build-and-test 人门的人工呈报项；挂起接缝（C2 refetch/C3 只读面增补）在 code-generation 计划按「端口协议注入位」设计。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
