# Incident Response 问题 — bilibili-capture

> 输入：[dashboards](../observability-setup/dashboards.md)/[alarms](../observability-setup/alarms.md)（观测面）+ deployment-pipeline 的 rollback-runbook（app 级事故既有处置）。单人单机——升级/值班/复盘模板均按 project.md 2026-11-01 learned 先例如实收敛，**零开放问题**。

## 问题清单

零开放问题——四个 runbook（B 站补全失效/播放大面积不可用/发布缺陷回滚/WebView 异常）、三级严重度定义、升级矩阵（本人+时间盒）全部落位。

## 模板问题映射

- **常见事故场景 runbook**：四场景在案（runbooks.md），均「本人可执行」。
- **严重级/响应时限**：P1 立即/P2 当天/P3 排队（无 MTTR 承诺面，如实）。
- **升级路径**：本人 + AI 会话，无更高层（escalation-matrix.md）。
- **复盘要求**：根因+处置如实记录，固化走 project.md Corrections 自学习环（incident-plan.md）。
