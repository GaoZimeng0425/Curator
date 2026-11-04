# 事故响应计划 — u-全意图

> 输入：[runbooks](runbooks.md)（六类故障手册）、[alarms](../observability-setup/alarms.md)（检测通道）、[security-design](../../construction/u7-browser-extension/nfr-design/security-design.md)（安全面）、[infrastructure-specification](../../construction/u7-browser-extension/infrastructure-design/infrastructure-specification.md)。单人单机：无 AWS Incident Manager 集成、无值班——计划=分级+时序+时间盒。

## 严重级定义

| 级 | 定义（本地口径） | 对应故障 | 响应时间盒 |
|---|---|---|---|
| P1 数据面 | 数据丢失风险/迁移失败/计数骤变 | R1、R6 | 立即处置；30 分钟未收敛→回滚 |
| P2 功能面 | 核心流程不可用（收录/发布门红/扫描权限） | R2、R3 | 当次使用前处置 |
| P3 呈现面 | 单点体验劣化（AX 偶发/配对失效） | R4、R5 | 顺手处置或延后 |

## 处置时序（统一骨架）

1. **自动补救先行**（已内建，等它跑完）：迁移幂等重试 / 批次 retry=failed∪pending / 提取 3s guard 降级 / 401 静默。
2. **诊断**：按 [runbooks](runbooks.md) 对应手册查症状。
3. **恢复**：P1 未收敛→回滚（previous DMG，分钟级 RTO）；P2/P3→修复。
4. **复盘**：P1/P2 必须复盘——新增/更新 runbook 行 + 必要时 learning 入库（§13 通道）；P3 记 deployment-log 失败趟即可。

## RTO/RPO（如实声明）

- RTO：重装 `.build/Curator.previous.dmg` ≈ 分钟级。
- RPO：**无自动备份**（第一版范围排除云同步/分享，scope-document 在案）——md 三本手册=事实源、用户自维护、应用永不写删（零损失面）；SwiftData 状态与图片库可部分重建（状态可重标、内容可重收录）；极端路径=手动备份 `~/Library/Application Support/Curator/` 与 SwiftData 容器（rollback-runbook 在案）。

## 通信

不适用——无外部干系人（单人自用）；事故记录即审计面（deployment-log/audit shards）。
