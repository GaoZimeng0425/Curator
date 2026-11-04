# SLO 达成报告 — u-全意图（首日基线）

> 输入：[slo-config](../observability-setup/slo-config.md)（SLI 定义）、[dashboards](../observability-setup/dashboards.md)、[deployment-log](../deployment-execution/deployment-log.md)、[test-results](../performance-validation/test-results.md)。首发当日（2026-11-01）基线；持续测量通道=每次发布门（无在线探针，[slo-config](../observability-setup/slo-config.md) 不适用节在案）。

## 首日基线（2026-11-01 发布实测）

| SLI | SLO 目标 | 首日实际 | 判定 |
|---|---|---|---|
| Swift 全量测试通过率 | 100% | 238/238（233 单测+5 UI） | 达标 |
| extension 测试通过率 | 100% | 48/48 | 达标 |
| 覆盖率（extension） | ≥80% | 94.31%（u7 code-gen 实测） | 达标 |
| 覆盖率（Swift 单元增量） | ≥80% | 各单元新增文件均 ≥80%（口径 A） | 达标 |
| 搜索就绪（千条） | <200ms | 28ms | 达标（7× 余量） |
| 面板/popup 就绪 | <300ms | 205ms / 断言过 | 达标 |
| 切换派生 | <100ms | 24ms | 达标 |
| 启动自检 | 退出码 0+统计 | 0+五类统计在位 | 达标 |

## 错误预算口径

无在线时序——预算以**发布门通过率**承载：本次发布 4 趟中 1 趟门红（AX 偶发，环境性非产品）、修复后全绿；产品级红灯 0。已知未关闭项：五项体感使用中验（[nfr-validation-matrix](../performance-validation/nfr-validation-matrix.md) 人裁决在案）。
