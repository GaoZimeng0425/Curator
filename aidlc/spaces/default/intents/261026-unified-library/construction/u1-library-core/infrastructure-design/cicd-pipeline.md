# 交付流水线设计 — u1-library-core

> 输入：[安全设计 security-design](../nfr-design/security-design.md)、[逻辑组件 logical-components](../nfr-design/logical-components.md)、[组件目录 components](../../../inception/domain-design/components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。本项目无 CI、无云设施（团队规则 `team.md` `## Deployment`）；library 类型单元只设计**本地交付流水线**（`produces_kinds`：cicd-pipeline 覆盖 library）。发布打包（archive→.app→自签→DMG→/Applications，NemoNotch build.sh 参考模式）属交付后段，本文件不重复设计。

## 流水线总览（Bolt 生命周期）

| 步骤 | 内容 | 门 |
|---|---|---|
| 1. 分支 | `bolt-<id8>_<slug>` 分支自 `main` 检出（团队规则：单主干 + squash） | — |
| 2. TDD 开发 | 先写失败测试 → 实现至绿 → 重构（团队 `## Testing Posture`：Methodology=tdd；既有 20 用例保持绿） | 全量测试绿 |
| 3. 格式与静态检查 | SwiftFormat（格式）+ SwiftLint（规则，0 error / warning 可留）——配置文件随本单元功能块落地（tech-stack-decisions T7） | C/D 两项过 |
| 4. 验证命令 | `xcodebuild test -scheme Curator -enableCodeCoverage YES`（意图已批准的 Construction 验证命令） | 测试全绿 |
| 5. 覆盖率硬门槛 | `xcrun xccov view --report` 读数，**行覆盖率 ≥80% 为硬门槛**（本阶段 Q1=A）：低于不合入，突破需用户明确豁免并留痕 | ≥80% |
| 6. squash 合入 | 四项质量门（本阶段 Q2=A,B,C,D）全过后，squash 为 `main` 单提交（提交名 = Bolt slug） | 门 2-5 全绿 |

## 构建与测试集成

- 构建唯一事实来源 `project.yml`（XcodeGen 生成工程；ALWAYS 规则约束变更路径）；新增 Pulse 依赖（nfr-design Q2）经 SPM 在 `project.yml` 声明后重新生成。
- 测试执行沿用验证命令；本单元新增用例：五类模型/判重归并/更新语义/查询纯函数契约 + 千条合成数据计时基准（NFR1.1/NFR3.1，tech-stack-decisions T5），全部 `inMemory` 隔离（ALWAYS 规则）。
- 覆盖率读数本地报告（`xcrun xccov view --report`），数值随 Bolt 交付摘要一并呈报。

## 部署与回滚（本机单环境）

- **环境**：本机唯一（无 dev/staging/prod 区分；`team.md` `## Deployment` 明示无部署目标）。
- **「部署」= 合入后本地构建运行**：`main` 上直接 `xcodebuild build` 起 app 验证启动自检；骨架检查点用验证命令 + 人批（skeleton ON 规则）。
- **回滚**：退回上一提交重新构建（`git revert` / 重建）；SwiftData 无 schema 破坏性变更（本单元新模型独立于既有 UserStateStore 容器语义，兼容评估按 ALWAYS key 规则执行）。

## 密钥与配置

- 本单元**无密钥**：零网络（NFR7.1）、无凭据、无配置文件敏感项。收录通道 token（契约 C4）属 U3，届时经 Keychain 管理，不入库不入 git。

## 与后续阶段的衔接

- build-and-test 阶段按本流水线门执行并汇总覆盖率；ci-pipeline 阶段按「无 CI」既定决策记录豁免（Affirmed deviation：本地执行替代 CI，访谈 Q4）。
- 本文件的四门清单是该阶段的执行依据；任何门的放宽都属用户级决策并留痕。
