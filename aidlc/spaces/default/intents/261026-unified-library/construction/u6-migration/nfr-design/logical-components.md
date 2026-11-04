# 逻辑组件清单 — u6-migration

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[安全需求 security-requirements](../nfr-requirements/security-requirements.md)。library 类型；为 Infrastructure Design 提供组件视图。

## 组件清单

| 组件 | 职责 | 故障域 | 爆炸半径 |
|---|---|---|---|
| C-1 MigrationRunner | 迁移编排（检测/解析/建条目/挂状态/校验）+ MigrationState 管理 | 进程内 | 迁移失败不阻断画廊（差异态可用）；无标记时重启重跑（幂等收敛） |
| C-2 LegacyReportSource | md 全量解析（DailyReportParser 退役封装，只读） | 本地文件 | 单文件损坏跳过入清单，不阻断其余 |
| C-3 LegacyStoreReader | 旧 SwiftData 可失败只读打开（R-01：不继承 fatalError）；LegacyUserMark 读取 | 本地文件 | 打开失败→清单行（可重试），不崩溃 |
| C-4 ItemDraftSource 注入位 | key 推导唯一入口（C1 draft 增补；落地前注入协议+临时实现调 U1 语义） | 协议边界 | 增补落地后接线；临时实现与 U1 一致性由测试断言 |
| C-5 MigrationReport 落盘 | 报告+差异清单随 MigrationState 持久化（留档可查——fd R-10 吸收） | UserDefaults/本地文件 | 只读呈报 |
| C-6 MigrationFirstRunCard 状态面 | 卡状态语义（detecting/running/passed/discrepancies）+ 接受残余差异确认 | 值语义（U4 呈现） | 局部 |

## 隔离与共享资源

- 零持久化所有权新增：写入全经 C1；标记/报告落 UserDefaults 与本地只读文件。
- 网络零面；旧 md/旧库只读（孤儿原位保留）。
- 测试边界：合成旧库（LegacyFixtures）+ inMemory 新库 + 临时目录 md——零真数据零磁盘副作用（ALWAYS 规则精神）。

## NFR 方案落点

| ID | 方案 | 落点 |
|---|---|---|
| NFR4.1 | md 只读+哈希比对 | C-2 |
| NFR4.2 | 旧库只读保留（可失败打开） | C-3 |
| NFR4.3 | key 唯一入口 | C-4 |
| NFR4.4 | C1 原子写入+幂等 | C-1 |
| R-08 | 比对口径 origin=report + 接受残余出口 | C-1/C-5/C-6 |
| NFR5 | 损坏 md 跳过继续 | C-2 |
| NFR7 | 零网络 | 全部 |
