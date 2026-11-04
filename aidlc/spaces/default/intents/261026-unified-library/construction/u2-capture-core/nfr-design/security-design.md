# 安全设计 — u2-capture-core

> 输入：[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。U2 kind=library：产安全设计与逻辑组件清单；设计模式层面（含 R-05 硬上界机制的定稿）。

## 网络边界设计（NFR7.3/NFR7.4）

- **出网收敛**：全单元唯一出网点为 `MetadataFetcher`；以**会话工厂**（`URLSession` 配置集中构造）承载全部网络策略——两 GET 上限、方法 GET-only、字节封顶（HTML 8MB / favicon 1MB，流式计数超限即取消）、禁页面资源加载。CaptureService/CaptureTypeInference 零网络 import（模块边界即安全边界，code 期以 import 审计断言）。
- **解析面**：HTML 只做 head 区字符串级提取（`og:title`/`og:site_name`/`<title>` 兜底/favicon 声明），无 DOM 遍历、无脚本求值（NFR7.4）。
- **凭据**：零凭据零 token；C4 token 属 U3。

## fetch 硬上界设计（本阶段 Q1=A，R-05 闭合）

- **两层超时**：会话配置 `timeoutIntervalForRequest=2s`（空闲快失败）+ `timeoutIntervalForResource=4s`（单 GET 含重定向链的资源级硬上界）——滴流响应最坏 4s 被系统硬切，≈4s 上界有机制支撑；零自定义计时代码。
- 字节封顶与超时互补：容量界（MB）与时间界（s）双轴，任一触发即按失败降级（NFR5：降级不阻断收录）。

## 降级与错误设计

- fetch 失败/超时/超限 → 降级裸链接（`created(item, metadataDegraded: true)`），错误经记录器协议（u1 PulseLog 模式）留痕后**不再上抛**（收录继续）。
- favicon 单独失败 → 仅无图标，条目照常入库（独立降级）。
- C1 端口异常 → 上抛调用方（编排失败与网络降级分流）。
- 无重试设计：补抓为唯一恢复路径（AC1.2.3 手动触发，BR2.4）——单用户本地语境不做自动重试/熔断（过度设计）。

## 合规

维持 [security-requirements](../nfr-requirements/security-requirements.md) 结论：无外部合规约束，本地单机。
