# 反馈环 — u-全意图（下一 Ideation 周期输入）

> 输入：全 Operation 阶段产物（[incident-plan](../incident-response/incident-plan.md)、[nfr-validation-matrix](../performance-validation/nfr-validation-matrix.md)、[deployment-log](../deployment-execution/deployment-log.md)）。本文件=工作流收口时点对下一周期的输入清单。

## 运营期反馈通道（日常）

1. **使用中验发现体感问题** → 对应 [runbooks](../incident-response/runbooks.md) 手册处置（R1-R6）→ 处置结果回填 [nfr-validation-matrix](../performance-validation/nfr-validation-matrix.md) 状态列。
2. **门红/偶发** → deployment-log 失败趟表 + learning 入库（§13 通道已沉淀 7 条：AX 偶发/发布门不可绕/失败趟留档/单人如实收敛等）。
3. **数据面异常** → 冒烟统计比对（R6 手册）。

## 下一周期候选输入（按来源与成熟度排序列出，未裁决）

| # | 候选 | 来源 | 成熟度 |
|---|---|---|---|
| 1 | 真实旧库迁移场景验收（体感⑤的正式闭环） | nfr-validation-matrix 使用中验 | 等真实使用触发 |
| 2 | 云同步/备份（RPO=0 自动备份） | scope-document 第一版排除项 + incident-plan RPO 如实声明 | 需求出现时访谈 |
| 3 | 全 target 覆盖率补测（71.13%→更高） | 口径 A 裁决已知缺口 | 维护痛出现时访谈（UI 测试 vs ViewInspector） |
| 4 | AX 偶发的发布前覆盖窗自动暂退（脚本化） | AX 偶发 learning | 若频发再议 |
| 5 | DMG 外的正式分发（公证 notarization/网站分发） | 自签=TeamIdentifier not set（本机形态足够） | 分发给他人时必做 |

## 收口状态

29/29 阶段完成即本意图闭环；Curator 0.1.0 (build 3) 在产（本机唯一环境），发布/回滚/事故通道全部在案可用。
