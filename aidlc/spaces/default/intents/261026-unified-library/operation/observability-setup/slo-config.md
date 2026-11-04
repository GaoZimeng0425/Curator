# SLO/SLI 配置 — u-全意图

> 输入：[monitoring-design](../../construction/u4-gallery-ui/infrastructure-design/monitoring-design.md) SLI/SLO 表（u4/u7 在案）、[performance-design](../../construction/u5-design-gallery/nfr-design/performance-design.md) 计时预算、[quality-gates](../../construction/ci-pipeline/quality-gates.md)。本地形态：SLO 由测试断言与发布门承载（无在线探针）。

## SLI/SLO

| SLI | SLO 目标 | 测量窗口 | 承载通道 |
|---|---|---|---|
| Swift 全量测试通过率 | 100%（238 基线） | 每次发布（build.sh 门 A） | xcresult |
| extension 测试通过率 | 100%（48 基线） | 每次发布（门 A″） | vitest |
| 覆盖率（extension） | ≥80% | 每次发布 | vitest coverage |
| 覆盖率（Swift 单元增量） | ≥80%（口径 A 人门裁决 2026-10-31） | 每个 Bolt 合入 | xccov |
| 搜索数据就绪（千条） | < 200ms（NFR1.2） | 每次全量跑 | GalleryModelTests 计时断言 |
| 面板唤起数据就绪 | < 300ms（NFR2.1/2.4） | 每次全量跑 | CapturePanelModelTests/popupState 断言 |
| 分区/筛选切换派生 | < 100ms（NFR3.3） | 每次全量跑 | GalleryModelTests 计时断言 |
| 启动自检 | 退出码 0+统计输出 | 每次安装后 | 冒烟通道 |

## 不适用项

在线可用性/延迟百分位/错误率时序 SLO——无服务端无流量面（各单元 infrastructure-specification 网络拓扑=零服务端）；百分位口径只存在于计时断言的「上限断言」形态。全 target 覆盖率 71.13% 为已知缺口（口径 A 裁决在案，非本阶段新增目标）。
