# Performance Validation 问题 — bilibili-capture

> 输入：u2/u3 performance-requirements（目标定义）、[dashboards](../observability-setup/dashboards.md)（承载面）。单机单人无负载面——验证口径延续 build-and-test 阶段裁定（评审断言+眼验，无自动化性能套件），**零开放问题**。

## 问题清单

零开放问题——负载测试 N/A（零负载面声明）、NFR 矩阵 6/7 Met、播放启动 <3s 待眼验（已列体感面板）。

## 模板问题映射

- **负载测试环境/工具**：N/A（单用户桌面应用，无服务端可压）。
- **延迟/吞吐目标达成**：目标全为渲染/播放体验面——评审断言在案，眼验承载。
- **瓶颈识别**：无生产指标面（observability-setup 已声明）；疑似面走眼验→runbook 4。
