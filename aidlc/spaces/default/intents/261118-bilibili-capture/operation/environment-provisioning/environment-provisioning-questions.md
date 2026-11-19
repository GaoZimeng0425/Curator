# Environment Provisioning 问题 — bilibili-capture

> 输入：[cd-config](../deployment-pipeline/cd-config.md)、environment-inventory.md（本机工具链实测）。无云端环境——按「本机即唯一环境」先例（project.md 2026-11-01 learned），AWS 模板四问全部映射为不适用项，**零开放问题**。

## 问题清单

零开放问题——本机工具链实测快照 + 10 项验证矩阵全部落位（见 validation-report.md），无待决项。

## AWS 模板四问映射

- **环境是否按基础设施设计供给**：映射为本机工具链盘点（environment-inventory.md 六件套实测在案）——供给=既有工具链，零新增。
- **VPC/子网/安全组/NACL 是否正确**：N/A（零云设施、零 IaC）。
- **Secrets Manager / Parameter Store 注入**：N/A（无云凭据；B 站 view API 无鉴权，应用零凭据面——NFR-S3）。
- **跨账号/跨 VPC 连通**：N/A（无跨环境；本机即唯一环境）。
