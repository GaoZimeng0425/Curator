# Incident Response 问题 — u-全意图

> 输入：[dashboards](../observability-setup/dashboards.md) 与 [alarms](../observability-setup/alarms.md)（观测面与告警条件）、各单元 [security-design](../../construction/u1-library-core/nfr-design/security-design.md)（全 7 单元）、[infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)（本机形态）、[rollback-runbook](../deployment-pipeline/rollback-runbook.md)（既有回滚手册）。reliability-design 全仓不存在——按 stage 规则从已批需求（FR6.2 迁移幂等等）与部署证据推导，明示不发明。

## 问题清单

（零开放问题——模板五问在单人单机形态全部已有裁决或由既有在案文档覆盖）

- 最可能故障模式？→ 六类：迁移首启失败 / 手册目录隐私权限拒（LibraryStore 诊断分支在案）/ 发布门红 / AX UI 测试偶发（learning 在案）/ 扩展配对失效 / 数据计数骤变（冒烟比对）。
- 升级路径与值班？→ 单人=唯一响应人，无值班轮换——升级=按严重级自处理（重试→回滚→修复重发布）。
- 自动化补救？→ 已内建：迁移幂等重试（FR6.2）、批次打标签 retry=failed∪pending（u5）、提取 3s guard 静默降级（u7）、401 静默拒绝（NFR7.11）。
- 事故期通信？→ 不适用（无外部干系人；单人自用）。
- RTO/RPO？→ RTO=重装 `.build/Curator.previous.dmg` 分钟级；RPO=无自动备份（第一版范围排除云同步/分享——scope-document），md 三本手册为事实源永不写删（NEVER），极端路径手动备份已在 rollback-runbook 在案。

## Consolidated Summary Confirmation

- **runbooks**：六类故障各自「症状→诊断→处置→验证」短手册，复用既有 rollback-runbook 与 build.sh 通道（不另造 SSM/Automation——零云）
- **incident-plan**：严重级三级（P1 数据面/P2 功能面/P3 呈现面）+ 处置时序（先幂等重试再回滚再修复重发布）
- **escalation-matrix**：单人矩阵——升级列全部收敛为「本人 + 时间盒」；无外部联系人可列（如实，不造空表）
- **红线贯穿**：任何处置不得写删 md 三本手册；pairToken 不入日志；不削弱测试

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
