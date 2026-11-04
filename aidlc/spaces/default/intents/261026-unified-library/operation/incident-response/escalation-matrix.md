# 升级矩阵 — u-全意图

> 输入：[incident-plan](incident-plan.md)（分级）、[dashboards](../observability-setup/dashboards.md)、[security-design](../../construction/u1-library-core/nfr-design/security-design.md)。单人单机——矩阵如实收敛为「本人+时间盒」，不造空表虚列外部联系人。

## 矩阵

| 级 | 第一响应 | 时间盒内未收敛→ | 最终升级 |
|---|---|---|---|
| P1 | 本人（开发者=用户=运维） | 回滚 previous DMG 保数据 | 无更高层——回滚态即为安全态，修复无时限压力 |
| P2 | 本人 | 修复或临时绕行（如重新授权权限） | 同上 |
| P3 | 本人 | 记录后延后 | 同上 |

## 依据

- 团队构成=单人+AI 协作（team.md 在案）：无 on-call 轮换、无外部供应商、无PagerDuty 类通道。
- 安全事件（如 pairToken 疑似泄露）：处置=app 内「重置配对」（token 即失效）+ 重配对——单机回环面（127.0.0.1）外无暴露，security-design 各单元在案。
- 灾备：见 [incident-plan](incident-plan.md) RTO/RPO 节（无 AWS Backup 等价物——本地手动备份路径在案）。
