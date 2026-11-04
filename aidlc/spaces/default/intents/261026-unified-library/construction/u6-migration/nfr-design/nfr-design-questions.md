# NFR 设计问题 — u6-migration

> 本阶段无新开放问题：所有 NFR 口径已在 nfr-requirements 定稿（Q1=A 合成旧库验证、各安全子号）；唯一设计动作=把 R-01（旧库可失败只读封装）落进组件清单。以下为阶段摘要确认。

## Consolidated Summary Confirmation

- **旧库读取改为可失败只读封装**（吸收 R-01）：LegacyStoreReader 以可失败初始化打开旧 SwiftData 文件（不沿用 UserStateStore 的 fatalError init），失败映射错误矩阵「旧 SwiftData 读失败」清单行——杜绝首启崩溃循环。
- 其余沿 nfr-requirements 定稿：零网络、md 只读哈希、C1 原子写入、合成旧库验证。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
