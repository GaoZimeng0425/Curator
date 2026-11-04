# 告警（Alarms）— u-全意图

> 输入：[monitoring-design](../../construction/u7-browser-extension/infrastructure-design/monitoring-design.md)（无自动告警在案）、[security-design](../../construction/u1-library-core/nfr-design/security-design.md)（全单元；日志卫生）、[rollback-runbook](../deployment-pipeline/rollback-runbook.md)（回滚触发条件）。单机单人无 SNS 路由——告警=挡门红灯+呈现面+回滚条件。

## 告警定义

| 告警 | 条件 | 严重级 | 路由到 |
|---|---|---|---|
| 发布门红灯 | build.sh 双栈门任一失败（[quality-gates](../../construction/ci-pipeline/quality-gates.md) A/A′/A″/C/D） | 阻断 | 发布终止；修复后重跑 |
| 冒烟失败 | 安装后自检退出码非 0 / 统计输出缺失 | 阻断 | rollback-runbook 触发条件①（重装 previous DMG） |
| 迁移连续失败 | 首启迁移重试无效（FR6.2 幂等重试先行，连续失败才升级） | 高 | rollback-runbook 触发条件② |
| 运行期错误 | 取数/提交/打标签批次失败 | 呈现 | 应用内三态（不白屏不崩版）+ Pulse 留痕（查看：[log-queries](log-queries.md)） |
| 准入失败 | CaptureServer 收到无 pairToken/失效 token 请求 | 低 | 401 静默拒绝（NFR7.11；不记 token 值） |

## 升级路径

单人=唯一响应人：阻断级→本人修复；高→按 runbook 回滚后修复过门再发布。无值班/通知链（无团队）。
