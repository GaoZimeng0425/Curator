# 监控设计 — u7-browser-extension

> 输入：[性能需求 performance-requirements](../nfr-requirements/performance-requirements.md)、[安全需求 security-requirements](../nfr-requirements/security-requirements.md)。双栈本地形态；「监控」= 自动测试断言 + 应用内留痕 + 人工体感清单。

## Metrics & KPIs

| Metric | Source | Threshold | Why it matters |
|---|---|---|---|
| popup 状态机转移完整性 | vitest popupState 全转移用例 | 五原因枚举全覆盖（NFR2.4/6.4） | 失败态不静默 |
| 2s 超时行为 | vitest fake timers（captureClient） | 超时必达 timeout 态（C4 M5） | 不与服务端竞速 |
| 3s 提取 guard 双路径 | vitest fake timers（提取器） | 超时臂+降级臂都绿（NFR3.6） | 降级不阻塞 |
| 目的地收敛 | vitest 断言（favicon 唯一豁免） | 非 127.0.0.1 调用即红（NFR7.10） | 零出网 |
| pairToken 生命周期 | Swift CaptureServerTests 扩展 | 200/401 字节级一致+重置失效（NFR7.11） | 准入控制集 |

## Alerts

| Alert | Condition | Severity | Routes to |
|---|---|---|---|
| （无自动告警） | — | — | 双栈测试红灯挡合并；运行期失败呈现于 popup/设置页 |

## SLIs / SLOs

| SLI | SLO target | Measurement window |
|---|---|---|
| Swift 全量测试通过率 | 100%（A 门，225+新增） | 每次 Bolt 合入前 |
| extension vitest 通过率 | 100%（双栈门） | 每次 Bolt 合入前 |
| 覆盖率双口径 | extension ≥80%（vitest coverage）+ Swift 侧沿既有双口径 | 每次 Bolt 合入前 |

## Logs & Tracing

- 扩展侧：无持久日志（console 仅开发期；生产不输出 pairToken）。
- Swift 侧：顺带改动的错误经 Pulse 留痕（沿记录器协议；pairToken 不入日志）。
- 呈报面 = build-and-test 人门体感清单（配对→收录→正文可读→重置失效→键盘走查）。
