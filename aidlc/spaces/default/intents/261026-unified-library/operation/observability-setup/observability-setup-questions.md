# Observability Setup 问题 — u-全意图

> 输入：各单元 [performance-design](../../construction/u4-gallery-ui/nfr-design/performance-design.md)（u4/u5/u7 计时断言与帧率验收）、[security-design](../../construction/u1-library-core/nfr-design/security-design.md)（全 7 单元；日志卫生：pairToken 不入日志）、[monitoring-design](../../construction/u4-gallery-ui/infrastructure-design/monitoring-design.md)（u4/u5/u7 同口径：监控=测试断言+应用内留痕+体感清单）、[infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)（本机形态）。reliability-design 全仓不存在——按 stage 规则从已批需求+部署证据推导，不发明缺失设计。部署态=Curator 0.1.0 已装（deployment-log 在案）。

## 问题清单

（零开放问题——模板五问在本地单机形态全部已有裁决，映射如下）

- 黄金信号（延迟/流量/错误/饱和）？→ 本地无服务端信号面；对应面=计时断言（搜索<200ms/面板<300ms/切换<100ms）、零出网审计、三态错误呈现、按需占用（无容量概念）——各单元 monitoring-design Metrics 表在案。
- SLO/SLI？→ 测试通过率 100% + 覆盖率门槛（extension ≥80% + Swift 单元增量 ≥80% 口径 A）——合入门口径不变。
- Dashboard 布局？→ 不适用云端面板；呈报面=Pulse 应用内日志查看器 + build-and-test 体感清单 + 发布日志。
- 日志保留与聚合？→ Pulse 本地日志库（u1 记录器协议注入）；扩展侧无持久日志（console 仅开发期）；pairToken 永不入日志。
- 分布式追踪？→ 不适用（单机无跨服务调用链）；错误留痕沿记录器协议即本地「追踪」。

## Consolidated Summary Confirmation

- **形态声明**：本地单机零云——CloudWatch/SNS/X-Ray 模板全部映射为本地等价物；六份产物（dashboards/alarms/slo-config/log-queries/tracing-config/anomaly-config）按「测试断言+Pulse 留痕+体感清单」三通道如实落档，不发明不存在的监控面
- **SLI/SLO**：全量测试通过率 100%（每次发布/合入门）+ 覆盖率双口径门槛 + 三条计时预算（200/300/100ms，XCTest 计时断言承载）——与 quality-gates 完全一致，无新增门槛
- **告警**：无自动告警（单机单人）——「告警」= 双栈门红灯挡发布 + 应用内三态失败呈现 + 回滚触发条件（rollback-runbook 在案：冒烟失败/迁移连续失败）
- **日志**：Pulse 查询路径（app 内查看器）+ 冒烟统计通道 `--curator-dump-stats`；日志卫生红线=pairToken 不入日志（security-design×7 在案）
- **异常面**：AX 偶发处置（已入 project.md learning）+ 迁移幂等重试边界（FR6.2 连续失败才回滚）

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
