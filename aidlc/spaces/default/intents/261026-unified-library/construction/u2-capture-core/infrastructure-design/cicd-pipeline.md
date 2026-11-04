# 交付流水线设计 — u2-capture-core

> 输入：[安全设计 security-design](../nfr-design/security-design.md)、[逻辑组件 logical-components](../nfr-design/logical-components.md)、[组件目录 components](../../../inception/domain-design/components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。本单元无新增基础设施面——**沿用 U1 已批准的本地交付流水线**（u1 cicd-pipeline.md：Bolt 六步、四门必过、80% 硬门槛，适用每个 Bolt，infrastructure-design Q1=A/Q2=A,B,C,D 已定）；本文件只落 U2 特有内容。无 CI、无云设施。

## U2 的质量门执行（与四门对齐）

| 门 | U2 内容 |
|---|---|
| A 全量测试 | `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿（既有 51 用例 + U2 新增，零削弱） |
| B 覆盖率 ≥80%（硬） | `xcrun xccov view --report` 双口径呈报（全 target / 本单元新增文件）；U2 新文件以 mock session 全覆盖网络路径 |
| C SwiftFormat | `swiftformat --lint` 校验不过即挡入 |
| D SwiftLint | 0 error（warning 可留） |

## 本单元测试命令（scoped，写入 unit-test-instructions）

- Runner 验证：`xcodebuild test -scheme Curator -only-testing:CuratorTests/LibraryCoreStoreTests`（既有套件证明 runner 可用）
- U2 套件命令：`xcodebuild test -scheme Curator -only-testing:CuratorTests/CaptureTypeInferenceTests -only-testing:CuratorTests/MetadataFetcherTests -only-testing:CuratorTests/CaptureServiceTests -only-testing:CuratorTests/CapturePortTests`（名称以 code-generation 计划为准）
- 网络零真连：mock session（URLProtocol stub）承载全部 fetch 用例（T5）——本地跑无外部依赖。

## U2 特有风险与流水线挂钩

- **无网络依赖的测试**是硬约束：任何用例不得真出网（NFR7 审计断言在测试内以 mock session 计数钉死）。
- 契约接缝（R-02 留开项）：`degradedMetadata` 命名统一与 C-4 补全在 code-generation 计划里作为显式步骤吸收（u3/u4 联调前完成）。
- 超时口径（R-01 留开项）：单 GET 硬上界 4s、步骤最坏 ≈8s 的口径修正同样写入 code-generation 计划，mock session 断言按「请求级 2s + 资源级 4s」两层验证。

## 与后续阶段衔接

- build-and-test 按 U1 四门执行并汇总覆盖率双口径；ci-pipeline 按「无 CI」既定豁免记录。
