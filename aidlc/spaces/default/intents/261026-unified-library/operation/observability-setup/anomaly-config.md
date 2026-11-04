# 异常检测配置（Anomaly）— u-全意图

> 输入：[monitoring-design](../../construction/u7-browser-extension/infrastructure-design/monitoring-design.md)、[rollback-runbook](../deployment-pipeline/rollback-runbook.md)（触发条件）、[deployment-log](../deployment-execution/deployment-log.md)（AX 偶发实例）。无 CloudWatch Anomaly Detection——本地异常面如下。

## 异常面与处置

| 异常 | 检测通道 | 处置（已入档） |
|---|---|---|
| 回归异常（代码劣化） | 双栈门红灯（发布/合入必跑） | 修复后重过门；不削弱用例（NEVER 规则） |
| AX UI 测试偶发 | 发布门 A 失败但隔离复跑通过 | 第三方覆盖窗拦截事件合成——隔离复跑确认后整体重跑（project.md learning 在案）；频发则发布前暂退覆盖窗应用 |
| 迁移异常 | 首启迁移报错 | 幂等重试先行（FR6.2）；连续失败→rollback-runbook 条件② |
| 数据异常（计数骤变） | 冒烟统计对比（条目/五类计数 vs 注入样本） | 发布时自动比对；偏离即冒烟失败阻断 |
| 准入异常 | CaptureServer 401 率 | 401 静默；配对重置流程回收（体感④含重置失效验证） |

## 不适用项

时序基线/统计异常检测（CloudWatch Lookout 类）——无持续指标流（发布时点测量形态）；不发明在线检测面。
