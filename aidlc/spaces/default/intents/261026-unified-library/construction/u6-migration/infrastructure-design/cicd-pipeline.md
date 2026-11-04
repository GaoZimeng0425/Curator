# 交付流水线设计 — u6-migration

> 输入：[安全设计 security-design](../nfr-design/security-design.md)、[逻辑组件 logical-components](../nfr-design/logical-components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)。沿用 U1 已批本地流水线（四门必过、80% 硬门槛）；无 CI、无云设施；本文件落 U6 特有内容。

## U6 的质量门执行

| 门 | U6 内容 |
|---|---|
| A 全量测试 | `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿（既有 116 用例 + U6 新增，零削弱） |
| B 覆盖率 ≥80%（硬） | xccov 双口径呈报（全 target / U6 新增文件）；合成旧库套件全覆盖迁移路径 |
| C SwiftFormat | `swiftformat --lint` 不过即挡入 |
| D SwiftLint | 0 error |

## 本单元测试命令（scoped）

- Runner 验证：`xcodebuild test -scheme Curator -only-testing:CuratorTests/GalleryModelTests`（既有绿）
- U6 套件（名称以 code-generation 计划为准）：`xcodebuild test -scheme Curator -only-testing:CuratorTests/MigrationRunnerTests`（合成旧库全景：归并样本迁移前后一致/孤儿保留不阻断/状态矩阵 100% 比对/损坏 md 跳过清单/md 哈希不变/幂等重跑无重复/完成标记闭环/中断续跑/接受残余差异出口/LegacyStoreReader 可失败打开）
- 退役验证：报告通道退役后写 md 断言零重扫（AC4.2.1）随套件执行。

## U6 特有风险与流水线挂钩

- **迁移是最高风险写路径**：合成旧库（LegacyFixtures）覆盖度是 NFR4 的证明基础——用例清单在 code-generation 计划逐条落。
- 留开项全部挂钩 code-generation 计划：fd R-08（比对口径 origin=report + 接受残余出口）、fd R-09（draft 签名对齐两方法形+字段集+关系边）、fd R-10（报告落盘载体写实：JSON 文件路径/编码/写入时机/保留策略）、nfr-design R-01（载体写实）、R-02（LegacyStoreReader=LegacyStateSource 落地并名）、R-03（NFR6 委托 U4 呈现注明）、nfr-req R-01（可失败只读封装——已在 nfr-design 落地设计）。

## 与后续阶段衔接

- build-and-test 执行四门并呈报覆盖率双口径；ci-pipeline 按「无 CI」豁免记录；**真实旧库手动迁移验收**（一次性、发布前人验）列入 build-and-test 人门呈报项。
