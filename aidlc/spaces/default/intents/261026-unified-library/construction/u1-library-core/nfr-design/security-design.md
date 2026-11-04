# 安全设计 — u1-library-core

> 输入：[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。本单元 kind=library：按 `produces_kinds` 产出安全设计与逻辑组件清单；性能/可扩展性/可靠性/可观测性设计工件不适用（service/ui 专属），其数据侧方案收进逻辑组件清单。

## 数据保护设计（NFR7.1 / NFR7.2）

- **基线：依赖系统层**（本阶段 Q1=A）。SwiftData 单容器（ADR-001）文件落在应用支持目录，保护链为：FileVault 全盘加密（用户系统级开启）→ macOS 应用沙盒容器隔离（目录访问受限）→ 本单元零网络能力（不 import 任何网络框架，延续 [security-requirements](../nfr-requirements/security-requirements.md) NFR7.1）。**应用层不再加密**：无合规约束、单人使用、本地性原则下，应用层加密只增加密钥管理与调试成本，不改变威胁面。
- **searchText 预计算本地化**（NFR7.2）：预计算在写路径内存中完成（拼接 + 大小写归一），产物仅入本地库；无云端索引、无出网副本。
- **不可变字段防篡改语义**：canonicalKey/type/capturedAt/origin 写后不可变；更新语义（显式覆盖 + tags 并集）保证收录重放不冲掉用户编辑。key 推导沿用 URLNormalizer 契约（ADR-004），最坏结果是错误归并而非代码执行。

## 输入校验策略

收录载荷按不可信输入处理（title/body/note 来自网页/扩展环境）：

1. **不解析原则**：searchText 预计算只做字符串拼接与归一，不解析内容——查询层（LibraryQuery）是纯函数过滤，无动态求值、无脚本执行面。
2. **超长内容**：存储侧不截断（完整保留用户内容），展示侧按 FR7.2 省略号语义截断（归属 UI 单元；见 functional-spec/entities 既有约定）。安全上无超长输入的代码执行面。
3. **边界收敛**：本单元唯一的跨单元输入面是既有 Swift 协议（契约 C1 library core port）；未来收录通道（契约 C4 本地 HTTP）的载荷校验在 U2/U3，本单元只接已成形字段。

## 错误暴露与日志设计（本阶段 Q2 决策）

- **引入 Pulse 日志库**（SPM；本项目第二个第三方依赖，取代 Kingfisher 唯一依赖地位；**更新 [tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md) T6 的「零新增依赖」表述**——本文件为该变更的正式记录，来源：nfr-design Q2 用户决策）。
- **数据层错误统一走 PulseLogger**：ItemStore/UserStateStore 的容器写入失败、upsert 异常路径以结构化日志留痕到 Pulse 本地日志库；调用方同时保留 throws 上抛（错误处理语义不变，日志是旁路留痕，不吞错）。
- **app 内查看**：PulseUI 查看器挂 Debug 菜单（薄 UI 既有入口），按等级/关键词过滤——出问题不需要 Console.app，应用内直接翻。
- 本单元**不启用** Pulse 的网络抓取能力（NFR7.1 零网络；网络留痕若 U2/U3 需要，由该单元另行决策）。

## 合规

无外部合规约束（本地单机、无个人信息出网）；维持 [security-requirements](../nfr-requirements/security-requirements.md) 合规节的结论。
