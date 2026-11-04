# 安全设计 — u6-migration

> 输入：[安全需求 security-requirements](../nfr-requirements/security-requirements.md)、[技术栈决策 tech-stack-decisions](../nfr-requirements/tech-stack-decisions.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)。本阶段设计动作=旧库可失败只读封装（R-01 吸收）+ 组件清单。

## 旧库读取设计（R-01 吸收，杜绝崩溃循环）

- **LegacyStoreReader 可失败初始化**：`init?(url: URL)` 以 ModelConfiguration 只读打开旧库文件，打开/读取失败返回 nil 并映射错误矩阵「旧 SwiftData 读失败」清单行（kind=countMismatch + detail 注明）——**不沿用 UserStateStore 的 fatalError init**（既有行为不进迁移路径）。
- 旧库打开成功后全只读；孤儿 mark 原位保留（BR6.3）。

## 迁移安全设计（沿 nfr-requirements 定稿）

- md 只读：文件句柄只读打开，迁移前后 SHA-256 比对钉死（NFR4.1）。
- key 推导唯一入口：C1 draft 增补/注入位（NFR4.3/BR6.1a）——迁移器内零归一化代码。
- 写入全经 C1（upsert/mark 原子；NFR4.4）；幂等重试收敛（BR6.5）。
- R-08 口径落地：校验比对只取 origin=report 条目与迁移挂载状态；「接受残余差异」为用户显式确认动作（确认后写 MigrationState.completed，清单随 MigrationReport 落盘留档）。
- 零网络：迁移器零网络 import（NFR7 侧）。

## 合规

无外部合规约束（本地单机）。
