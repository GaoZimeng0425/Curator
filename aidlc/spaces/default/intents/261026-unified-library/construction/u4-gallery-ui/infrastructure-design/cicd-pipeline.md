# 交付流水线设计 — u4-gallery-ui

> 输入：[性能设计 performance-design](../nfr-design/performance-design.md)、[安全设计 security-design](../nfr-design/security-design.md)、[逻辑组件 logical-components](../nfr-design/logical-components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。沿用 U1 已批本地流水线（四门必过、80% 硬门槛）；无 CI、无云设施；本文件落 U4 特有内容。

## U4 的质量门执行

| 门 | U4 内容 |
|---|---|
| A 全量测试 | `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿（既有 78 用例 + U4 新增，零削弱——收件箱快照语义用例按退役清单随功能移除并逐条记录，ADR-005/Q1=A 裁决在案） |
| B 覆盖率 ≥80%（硬） | xccov 双口径呈报（全 target / U4 新增文件）；Model/视图逻辑以计时断言与状态用例全覆盖 |
| C SwiftFormat | `swiftformat --lint` 不过即挡入 |
| D SwiftLint | 0 error |

## 本单元测试命令（scoped）

- Runner 验证：`xcodebuild test -scheme Curator -only-testing:CuratorTests/CaptureServiceTests`（既有绿）
- U4 套件（名称以 code-generation 计划为准）：`xcodebuild test -scheme Curator -only-testing:CuratorTests/GalleryModelTests -only-testing:CuratorTests/GalleryAccessibilityAuditTests -only-testing:CuratorTests/CapturePanelModelTests`（Model 计时断言 + accessibility audit + 面板状态机用例；XCUITest audit 用例进 CuratorTests target）
- **体感验收清单**（人工层，build-and-test 人门呈报勾选）：千条样本滚动 60fps、⌘⇧C/「+」唤起体感、VoiceOver 走查清单（焦点顺序/标签可读）、深浅色类型色切换。

## 挂起接缝的流水线挂钩

- C2 refetch / C3 只读面增补请求（owner u2/u3）落地前：U4 代码生成按**端口协议注入位**设计（协议定义在 U4 侧、实现随 owner 单元落地接线）——避免对未生效契约的直接调用；增补落地后接线改动作为对应 Bolt 的一部分。
- functional-design 六条留开项（inference 缝隙/tagCounts 缝隙/AC1.4.2/占位交互/表格截断/update 残留）全部列入 code-generation 计划的显式修订步骤。

## 与后续阶段衔接

- build-and-test 执行四门并呈报体感清单；ci-pipeline 按「无 CI」豁免记录。
