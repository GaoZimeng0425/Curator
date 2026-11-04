# 安全需求 — u1-library-core

> 输入：[功能设计 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。本单元 kind=library：按阶段 `produces_kinds`，性能/可扩展性/可靠性/可观测性工件不适用于本单元（分别属 service/ui），此处仅落安全需求与技术栈决策。

## 认证与授权

Curator 是本地单用户 macOS 应用（CodeKB `business-overview.md`：单人使用、无网络同步）。本单元**不引入任何认证/授权机制**：数据核心运行于应用进程内，无多主体访问面。唯一的外部输入面是未来的收录通道（U3 本地 HTTP，契约 C4 的 token 鉴权），本单元对其只做数据侧准备——不解析网络输入、不持有 token。

## 数据保护

| ID | 需求 | 追溯 |
|---|---|---|
| NFR7.1 | 本单元（数据核心）**零网络能力**：LibraryItem/UserMark 模型、ItemStore/UserStateStore、LibraryQuery 纯函数不 import 任何网络框架、不发起任何网络请求；收录期元数据抓取（FR2.4）与头像拉取的发起方在 U2/U3，本单元仅被动接收已抓取的字段 | NFR7（本地性） |
| NFR7.2 | `searchText` 预计算完全在本地内存完成（BR3.1），不产生云端索引或任何出网数据副本 | NFR7（本地性） |

- **存储边界**：SwiftData 单容器（ADR-001）落本地应用支持目录；UserMark 通过 canonicalKey 弱挂载（BR2.1），不复制正文内容，敏感面与主数据同域、无二次落盘。
- **不可变字段防篡改语义**：canonicalKey/type/capturedAt/origin 一经写入不可变（BR1.4），更新走显式覆盖 + tags 并集归并，防止收录重放意外冲掉既有用户编辑（tags 只增不减）。

## 输入校验与威胁考量

- **收录载荷是不可信输入**：五类条目的 title/body/note 等字段来自网页/扩展环境，可能含超长文本、控制字符或恶意构造。本单元的防线：
  1. searchText 预计算只做拼接与大小写归一（BR3.1），**不解析内容**——无注入面；
  2. 查询层（LibraryQuery）是纯函数过滤，不做任何动态求值/脚本执行；
  3. 超长字段的截断策略在写入侧（W1）处理，展示侧不做信任假设。
- **canonicalKey 碰撞/构造**：key 推导沿用 URLNormalizer 既有语义（ADR-004），最坏结果是错误归并而非代码执行；既有 20 个契约用例钉住该语义（项目规则 NEVER/ALWAYS，`project.md`）。
- **不适用面**：SQL 注入（SwiftData 无裸 SQL）、路径穿越（文件落盘属 U3 ImageStore，本单元无文件路径派生）、XSS（无 Web 渲染面；U7 扩展侧另行处理）。

## 合规

无外部合规约束（本地单机、无个人信息出网；范围文档排除云同步/分享）。数据主体是用户自己收藏的内容，按 NFR7 本地性原则不出设备。
