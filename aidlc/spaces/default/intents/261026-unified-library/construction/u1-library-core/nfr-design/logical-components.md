# 逻辑组件清单 — u1-library-core

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。library 类型单元的 NFR 数据侧方案（性能预算、可靠性前提）收编为组件级设计；为 Infrastructure Design 提供组件视图。

## 组件清单

| 组件 | 职责 | 故障域 | 爆炸半径 |
|---|---|---|---|
| C-1 ItemStore | LibraryItem 的写入/更新/upsert（BR1.1 判重归并、BR1.4 更新语义、BR1.5 tags 并集）；SwiftData 单容器（ADR-001） | 容器写入失败 | 收录写路径失败，浏览/查询不受影响（读路径无共享可变状态） |
| C-2 UserStateStore | UserMark 的挂载/移除（BR2.1/2.2）；canonicalKey 弱挂载 | 同容器 | 用户标记失败不影响条目数据 |
| C-3 SnapshotBuilder | searchText 预计算（BR3.1，写路径内存完成）与查询输入快照 | 纯内存 | 无落盘副作用；异常最多丢失一次预计算触发重算 |
| C-4 LibraryQuery（纯函数） | 五类分区/搜索/筛选/排序（BR3.2/3.3）；enum 命名空间 + static 函数，无状态 | 无（纯函数） | 零——不可变输入进、新值出 |
| C-5 PulseLogger | 数据层错误结构化留痕（[security-design](security-design.md) Q2 决策）；PulseUI 查看器挂 Debug 菜单 | 本地日志库 | 旁路留痕，失败不影响主流程（不吞错不阻塞） |
| C-6 薄切片 UI | 最简五类网格 + 搜索框 + 摘要弹层（仅验证 收→存→显→搜，U4 替换） | 进程内 | 临时件，无持久化职责 |

## 隔离与共享资源

- **共享资源唯一**：SwiftData 单 ModelContainer（C-1/C-2 共享）——唯一需要并发纪律的资源；沿用既有 `@MainActor` 隔离（app target 默认 MainActor，project.yml），容器访问收敛主线程，测试用 `inMemory: true` 隔离（零磁盘副作用）。
- **纯函数边界**：C-3/C-4 不触容器、不持状态——查询正确性与性能不依赖存储状态，可独立基准测试。
- **日志旁路**：C-5 以最小接口注入 C-1/C-2（记录器协议），实现可替换（Pulse ↔ 未来任何后端），数据层不反向依赖 Pulse UI。

## NFR 数据侧方案（组件级）

| ID | 方案 | 落点 |
|---|---|---|
| NFR1.1 | 千条查询 <200ms 数据侧预算：C-4 纯函数过滤 + C-3 searchText 预计算（免运行时全文拼接）；XCTest 千条合成数据计时断言（tech-stack-decisions T5） | C-3/C-4 |
| NFR3.1 | 滚动 60fps 数据侧前提：分区/切片级取数主线程单次执行有界；C-4 输出值类型切片（无 lazy I/O 陷阱），计时断言钉住 | C-4 |
| NFR7.1 | 零网络：C-1~C-6 全链路无网络 import；Pulse 仅启用日志能力不启用网络抓取 | 全部 |
| NFR7.2 | searchText 本地预计算、无出网副本 | C-3 |
| 数据完整性前提 | SwiftData 容器写入由框架事务管理；upsert 语义（BR1.1）保证重放不丢数据；迁移比对与原子落盘归属 U6/U3 | C-1 |
