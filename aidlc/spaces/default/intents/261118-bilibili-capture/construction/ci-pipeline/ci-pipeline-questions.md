# CI Pipeline 问题 — bilibili-capture

> 输入：三单元 code-generation/code-summary.md、build-and-test/build-and-test-summary.md、build-and-test/test-results.md、team.md 实践（访谈 Q1/Q4 已裁决）。**零开放问题**——全部关键问题在实践访谈与本意图先前阶段已裁决，按既有口径映射。

## 已裁决问题映射

- **CI 工具**：无（实践访谈 Q4=A affirmed deviation；上一意图 ci-config.md 同口径先例）——「合并前 CI 执行」替换为「合并前本地执行/build.sh 发布前门」，仓库无任何远端 CI 配置为裁决状态而非缺口。
- **分支策略**：单主干 trunk-based（访谈 Q1=A，每 Bolt squash 一提交）；本意图改动在 main 工作区，squash 单提交由收尾承载。
- **合并前质量门**：本地五门（编译/格式/静态检查/契约用例写而在场/追溯 sensor pass:true）——详见 quality-gates.md；发布前门 C/D/A/A′/A″ 见 ci-config.md。
- **工件仓库**：无（本地打包 DMG，Operation 阶段承载；回滚=退回上一提交重建）。
