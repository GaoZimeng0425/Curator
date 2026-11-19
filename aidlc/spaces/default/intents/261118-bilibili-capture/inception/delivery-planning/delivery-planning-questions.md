# 交付计划问卷 — bilibili-capture

> 战略题按团队实践与用户既有裁定代答;骨架验收命令为流程保留人裁项,已亲答。

## Q1. [交付] 先建什么?

- A. 走通骨架优先(team.md Walking Skeleton=ON):第一发 = u1 端到端薄片
- X. Other (please specify)

[Answer]: A(代答:实践裁定)

## Q2. [交付] 排序打分模型?

- A. 不引入正式 WSJF 打分——3 单元小 DAG,骨架优先 + 其后按价值捆包,理由写入 rationale
- X. Other (please specify)

[Answer]: A(代答:规模不值得仪式)

## Q3. [交付] 一发(Bolt)多大?

- A. 两发:Bolt1=u1(骨架,独立检查点);Bolt2=u2+u3 捆包(同批 Construction 流程走完,省一轮关卡)
- B. 三发(每单元一发)
- X. Other (please specify)

[Answer]: A(代答:用户流程成本评估「单元切大/少过几轮」;u2∥u3 无相互依赖,捆包合法)

## Q4. [交付] 并行还是串行?

- A. 串行(单人+AI;Bolt2 内 u2/u3 顺序执行,避免 Design.swift 并行触碰)
- X. Other (please specify)

[Answer]: A(代答:契约 Notes 提示的合并顺序风险)

## Q5. [交付] 骨架验收命令?(人裁,亲答)

[Answer]: 冒烟自检——build.sh 装好后 `--curator-dump-stats --curator-autoquit` 退出码 0,随后用户眼验「收一条 b23→条目完整+判重」(2026-11-18 亲答)

## Q6. [交付] 外部依赖会卡住谁?

- A. B 站 API/播放器无 SLA,但降级路径完备,不阻塞任何 Bolt;BiliSail 仅参考
- X. Other (please specify)

[Answer]: A(代答:RAID D1 + 降级矩阵)
