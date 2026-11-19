# Deployment Pipeline 问题 — bilibili-capture

> 输入：[ci-config](../../construction/ci-pipeline/ci-config.md)/[quality-gates](../../construction/ci-pipeline/quality-gates.md)（无 CI 豁免+本地双栈门在案）、team.md `## Deployment`（访谈 Q5=X 自定义：本地构建+打包安装）。无部署目标、无环境分层、零新增基础设施（三单元均纯 app-target 功能面）——全部关键问题已有访谈/实践裁决，**零开放问题**。

## 问题清单

零开放问题——部署策略/环境提升门/生产审批/回滚/特性开关五项均已有访谈或实践裁决，映射见下。

## 已裁决问题映射

- **部署策略**：本地直接安装（recreate）——无远端部署，发布=build.sh 本地打包（archive→codesign→DMG→安装→冒烟），与上一意图同口径。
- **环境提升门**：不适用（本机即唯一环境）；发布前门=CI 质量门（本地双栈门 C/D/A/A′/A″）+启动冒烟。
- **生产审批**：单人即审批（发布=本人运行 build.sh）。
- **回滚**：退回上一提交重新构建安装，或安装 keep-last 保留的旧 DMG（team.md 在案；本意图数据层评估见 rollback-runbook.md——零 id 派生变更、增量 frontmatter 键，回滚零数据损失）。
- **特性开关**：无（B 站收录为默认内建行为，无开关面）。
