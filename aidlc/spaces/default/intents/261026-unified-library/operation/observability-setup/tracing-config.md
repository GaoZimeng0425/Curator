# 追踪配置（Tracing）— u-全意图

> 输入：[monitoring-design](../../construction/u4-gallery-ui/infrastructure-design/monitoring-design.md)（「无分布式追踪（本地单机）」在案）、[performance-design](../../construction/u4-gallery-ui/nfr-design/performance-design.md)（预算路径分析）。无 X-Ray/OTel——单机无跨服务调用链。

## 追踪形态（本地等价）

- **错误链留痕**：捕获/提交/批量打标签失败的错误经记录器协议入 Pulse——单条记录即「跨度」，上下文（单元/操作）随协议字段带出。
- **关键路径人工追踪**：性能预算路径（面板唤起全主线程同步、提取 3s guard 双臂）在设计文档以路径分解在案，诊断时用 Instruments 抽查（不入门禁，[performance-design](../../construction/u4-gallery-ui/nfr-design/performance-design.md) 滚动节）。
- **跨进程边**：扩展→CaptureServer（C4）回环请求是唯一跨进程边；无 trace id 传播（单请求单事务，2s 超时自闭环；M5 契约在案）。

## 不适用项

分布式追踪采样/传播/后端——零服务端拓扑下不存在；不发明。
