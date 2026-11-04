# 监控设计 — u4-gallery-ui

> 输入：[性能需求 performance-requirements](../nfr-requirements/performance-requirements.md)、[技术栈决策 tech-stack-decisions](../../../u2-capture-core/nfr-requirements/tech-stack-decisions.md)（记录器模式）。本地单机应用无服务端监控面；本设计的「监控」= 应用内留痕 + 人工验收清单。

## Metrics & KPIs

| Metric | Source | Threshold | Why it matters |
|---|---|---|---|
| 搜索端到端数据就绪 | GalleryModelTests 计时断言（千条样本） | < 200ms（NFR1.2） | 找东西不卡顿（意图核心） |
| 面板唤起数据就绪 | CapturePanelModelTests 计时 | < 300ms（NFR2.1） | 不打断手头工作 |
| 分区/筛选切换派生 | GalleryModelTests 计时 | < 100ms（NFR3.3） | 浏览体感即时 |
| 千条滚动帧率 | 人工验收（Debug 千条样本） | 60fps 目标（NFR3.2） | 画廊流畅 |

## Alerts

| Alert | Condition | Severity | Routes to |
|---|---|---|---|
| （无自动告警） | — | — | 本地单机：失败呈现在应用内（三态）+ 测试红灯挡合并 |

## SLIs / SLOs

| SLI | SLO target | Measurement window |
|---|---|---|
| 全量测试通过率 | 100%（四门 A 门） | 每次 Bolt 合入前 |
| U4 新增文件行覆盖 | ≥ 80%（B 门硬门槛，口径按 cicd 留开项定夺） | 每次 Bolt 合入前 |

## Logs & Tracing

- 运行期错误留痕：沿 U1 记录器协议（Pulse 本地日志库），U4 视图层错误（取数失败/提交失败）经记录器写入，app 内 Pulse 日志查看器可查（不用 Console.app）。
- 无分布式追踪（本地单机）。
- Dashboard：不适用；呈报面 = build-and-test 人门的体感验收清单（帧率/VoiceOver 走查勾选项）。
