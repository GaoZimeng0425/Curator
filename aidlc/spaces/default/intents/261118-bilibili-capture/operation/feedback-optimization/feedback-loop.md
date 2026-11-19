# 反馈环 — bilibili-capture

> 输入：[dashboards](../observability-setup/dashboards.md)（体感面板）、[alarms](../observability-setup/alarms.md)、[deployment-log](../deployment-execution/deployment-log.md)（发布与失败趟）、performance [test-results](../performance-validation/test-results.md)（Pending 眼验）、[incident-plan](../incident-response/incident-plan.md)（复盘口径）。运营洞察回流 Ideation 的候选项清单。

## 已落位的反馈通道

- 事故教训 → project.md Corrections 自学习环（incident-plan 复盘口径；本意图实例：门 A 首跑抓笔误→修复→如实记失败趟）。
- 眼验结果 → 体感面板（九项清单）不合格项走 rollback 或下一迭代。

## 回流 Ideation 的候选项（下一迭代输入，按用户裁决取舍）

1. **av 形态站内播放**（已记录偏差，C2 回签 2026-11-19）：若存量 av 条目多或用户在意，可议「av→BV 在线换算」——当前裁定不做（零出网换算原则）。
2. **存量 b23 历史重复回填**（AC3.1.4 已接受风险 R-01）：一次性清理脚本候选。
3. **A3 拒绝页信号集校准**：眼验实测后若误判率高，httpRejected 通道接线（当前构造期校准点）。
4. **其它站点收录扩展**：B 站管线模式（纯函数链接识别→API 分支→canonical 判重）已验证可复制。

## 结论

反馈环闭环：观测面（dashboards/alarms）→ 判定（runbooks/矩阵）→ 回流（本清单）→ 下一意图由用户发起裁决。
