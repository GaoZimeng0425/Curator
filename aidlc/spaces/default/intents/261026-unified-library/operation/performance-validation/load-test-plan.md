# 负载验证计划 — u-全意图

> 输入：[performance-requirements](../../construction/u4-gallery-ui/nfr-requirements/performance-requirements.md)（u4/u5/u7）、[performance-design](../../construction/u5-design-gallery/nfr-design/performance-design.md)、[dashboards](../observability-setup/dashboards.md)。本地单机无吞吐/并发负载面（scalability-requirements/scalability-design 全仓不存在，如实声明）；「负载」= 千条数据集下的响应预算与真实帧率。

## 验证项与通道

| # | 验证项 | 负载形态 | 通道 | 承载 NFR |
|---|---|---|---|---|
| L1 | 搜索端到端数据就绪 | 千条合成样本 | XCTest 计时断言（发布门 A 内） | NFR1.2 <200ms |
| L2 | 面板唤起数据就绪 | 热键→Model 就绪 | XCTest 计时断言 | NFR2.1 <300ms |
| L3 | 分区/筛选切换派生 | 千条样本 | XCTest 计时断言 | NFR3.3 <100ms |
| L4 | 瀑布流分列纯函数 | 千条样本 | XCTest 计时+输出断言 | NFR3.5 辅助层 |
| L5 | 网格滚动真实帧率 | Debug 菜单千条样本 | **人眼验收**（无头 XCTest 测不了真实帧率——双层口径显式分工） | NFR3.2 60fps |
| L6 | 瀑布流滚动真实帧率 | Debug 菜单千条样本 | **人眼验收**（同上） | NFR3.5 60fps |
| L7 | popup 即时性 | 真机浏览器 | vitest 断言（初始态零异步）+ 人验 | NFR2.4 <300ms |
| L8 | 扩展提交窗口/提取 guard | fake timers | vitest | 2s/3s 预算 |
| L9 | 数据层基准 | 千条代表性查询组合 | LibraryCoreBenchmarkTests | U1 侧预算 |

## 执行时点

自动层（L1-L4、L7-L9）随每次发布门执行（build.sh 门 A/A″ 内建）；手动层（L5/L6 及体感③④⑤）在本阶段门上呈验（安装已完成，随时可验）。无 CloudWatch/X-Ray 证据面——证据=xcresult+vitest 输出+人验勾选。
