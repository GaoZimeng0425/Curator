# Environment Provisioning 问题 — u-全意图

> 输入：各单元 [infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)（本机原生形态/无外部服务/环境=本机唯一）×3（[u4](../../construction/u4-gallery-ui/infrastructure-design/infrastructure-specification.md)、[u7](../../construction/u7-browser-extension/infrastructure-design/infrastructure-specification.md) 同口径）、[cd-config](../deployment-pipeline/cd-config.md)（无远端 CD，发布=本地打包）。阶段为 CONDITIONAL（仅当 AWS 环境需供给时实质执行）——本项目零云设施，按「本机即唯一环境」盘点与实测落地。

## 问题清单

（零开放问题——AWS 模板四问在本项目全部已有裁决，映射如下）

- 环境（是否按 infra-spec 供给？）→ 本机唯一环境，无需供给动作；盘点 + 工具链实测即验证（各单元 infrastructure-specification `## Deployment` 环境行）。
- VPC/子网/安全组/NACL → 不适用（无云网络面；唯一网络面 = CaptureServer 回环 127.0.0.1，`bind(port: 0)` 系统随机端口 + ChannelDirectoryStore 落盘实际端口，无固定端口预留冲突面）。
- Secrets Manager / Parameter Store → 不适用（本地凭据 = pair.json，0600 权限 + SecRandom 32B，NFR7.11；无云端注入）。
- 跨账户/跨 VPC 连通 → 不适用（单机单用户，零跨环境连通）。

## Consolidated Summary Confirmation

- **环境形态**：本机即唯一环境（macOS 27.0.1 / arm64）；零云资源零供给动作——本阶段产物 = 本机环境盘点（environment-inventory）+ 工具链实测验证（validation-report）
- **工具链实测全绿**：Xcode 27.2 (27B52)、xcodegen 2.46.0、SwiftFormat 0.64.4、SwiftLint 0.65.1、node v24.22.1、pnpm 12.16.1（Swift 双栈 + 扩展栈各自就位）
- **签名证书**：`octok-dev` 在钥匙串有效（cd-config ③ codesign 自签取值来源；另有 NemoLOOPDev/VelaDev 在位不启用）
- **网络/端口**：CaptureServer 随机端口 + 目录落盘，无预留；**数据目录** `~/Library/Application Support/Curator/`（images/ 已建）；**扩展产物** `extension/.output/chrome-mv3/` 已构建（开发者模式装载，不入 DMG）
- **版本源**：git 3 commits、**0 tags** → build.sh 需无 tag 回退（取 project.yml `0.1.0`；build 号=commit 数=3）
- **首装状态**：/Applications/Curator.app 未安装——安装动作留给 Deployment Execution 执行 build.sh 时完成

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
