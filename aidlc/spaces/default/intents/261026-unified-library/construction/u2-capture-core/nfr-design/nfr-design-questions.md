# NFR 设计问题 — u2-capture-core

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [可靠性] fetch 硬上界机制（吸收 nfr-requirements R-05）？

背景：`timeoutIntervalForRequest` 是空闲计时器（数据到达即重置），滴流响应可无限续命单个 GET，≈4s 硬上界缺机制支撑。本阶段选落地机制。

A. 两层超时——请求级 `timeoutIntervalForRequest=2s`（快失败）+ 资源级 `timeoutIntervalForResource=4s`（整个 GET 含重定向链的硬上界）；系统机制、零自定义代码，滴流响应最坏 4s 被硬切
B. 任务级 wall-clock deadline——用 Task 取消 + 自计时器包住整个 fetch 步骤（≈4s），精确对应「fetch 步骤预算」语义，但自实现取消传播
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Consolidated Summary Confirmation

- **fetch 硬上界用两层超时**：请求级 `timeoutIntervalForRequest=2s`（快失败）+ 资源级 `timeoutIntervalForResource=4s`（每个 GET 含重定向链的硬上界）——系统机制零自定义代码，滴流响应最坏 4s 被硬切；R-05 就此闭合。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
