# 监控设计 — u5-design-gallery

> 输入：[性能需求 performance-requirements](../nfr-requirements/performance-requirements.md)。本地单机应用无服务端监控面；「监控」= 应用内留痕 + 人工验收清单（沿 u4 口径）。

## Metrics & KPIs

| Metric | Source | Threshold | Why it matters |
|---|---|---|---|
| 千条分列计算耗时 | MasonryLayoutTests 计时断言 | O(n) 上界内（千条量级毫秒级，NFR3.5 自动层） | 滚动前布局不卡首屏 |
| 列归属冻结稳定性 | MasonryLayoutTests 纯函数输出断言 | 比例修正后列归属零变化 | 滚动中不级联跳变 |
| 千条瀑布流滚动帧率 | 人工验收（Debug 千条样本） | 60fps 目标（NFR3.5 手动层） | 瀑布流流畅 |
| 批量打标签失败留痕 | BatchTaggingTests（Pulse 留痕断言） | 失败必有记录 | 不静默丢写（NFR4.7） |

## Alerts

| Alert | Condition | Severity | Routes to |
|---|---|---|---|
| （无自动告警） | — | — | 本地单机：失败呈现在操作条内联 + 测试红灯挡合并 |

## SLIs / SLOs

| SLI | SLO target | Measurement window |
|---|---|---|
| 全量测试通过率 | 100%（A 门） | 每次 Bolt 合入前 |
| u5 新增文件行覆盖 | ≥ 80%（B 门，双口径呈报） | 每次 Bolt 合入前 |

## Logs & Tracing

- 运行期错误留痕：BatchTagRunner 逐项失败经记录器协议写入 Pulse（app 内可查）。
- 无分布式追踪（本地单机）；呈报面 = build-and-test 人门体感清单（瀑布流滚动/多选批量打标/VoiceOver 走查勾选项）。
