# 技术栈决策 — u2-capture-core

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。沿用仓库既有技术面，**零新增依赖**。

## 决策表

| # | 决策 | 选择与理由 | 追溯 |
|---|---|---|---|
| T1 | 网络栈 | **URLSession**（系统自带）：两个原始 GET（HTML+favicon），各 2s **请求级超时**（timeoutIntervalForRequest）；HTML 8MB / favicon 1MB 响应上限；不引第三方 HTTP 库 | NFR7.3 |
| T2 | HTML 解析 | **字符串级 og:meta/title 提取**（正则/范围查找 head 区 `<meta property="og:title">`、`<title>` 兜底）：不引 SwiftSoup 等解析库——只取 meta 不遍历 DOM，依赖不值得（评审 R-10 建议 title 兜底，采纳） | FR2.4、AC1.2.1 |
| T3 | 并发模型 | **async/await + MainActor 编排**（fetch 挂起不阻塞主线程 UI；面板进行中状态）；沿用 app target 默认 MainActor 隔离 | NFR2 |
| T4 | 类型识别 | **enum 命名空间纯函数**（CaptureTypeInference，沿用仓库模式）：视频域名清单为可维护常量表 | BR2.1 |
| T5 | 测试隔离 | 网络**协议注入 mock session**（URLProtocol stub 或 fetch 闭包注入）：断言「恰两个原始 GET、各 2s 超时、方法 GET」；C1 端口用 inMemory 实现；零磁盘零真网络 | ALWAYS 规则、NFR7.3 |
| T6 | 第三方依赖 | **零新增**。日志沿用 Pulse 记录器协议——Pulse 系 u1 **nfr-design 阶段** Q2 决策（u1 nfr-requirements 的 tech-stack-decisions T6「零新增」系该阶段时点的正确记录，已被 nfr-design 决策更新）且已随 u1 code-generation 落地 `project.yml`；本单元仅按 U1 既定模式注入记录器 | u1 security-design（Q2）、project.yml |

## 性能预算（本阶段 Q1=B 定稿）

| 项 | 值 |
|---|---|
| HTML GET 超时 | 2s（请求级，timeoutIntervalForRequest——滴流响应同样截断） |
| favicon GET 超时 | 2s（请求级，同上） |
| fetch 步骤最坏（串行） | ≈4s——取代功能设计 BR2.3「2s 内成功」口径（BR2.5「各 2s」与本口径一致，BR2.3 以本文件为准） |

> **口径修订（2026-11-04，用户裁决=代码为准）**：请求级 2s→8s、资源级新增 15s——本表及 T1/T5 中的 2s/≈4s 数值以 [security-requirements.md 修订条](security-requirements.md) 为准；其余约束（GET-only、字节上限、mock 隔离）不变。
| 收录全路径上限 | ≤1 分钟（NFR2，余量充足） |
| HTML 响应上限 | 8MB，超限降级 |
| favicon 响应上限 | 1MB，超限降级 |
| 验证方式 | mock session 计时/计数断言随本地测试（U1 T5 测试内基准模式延续） |
