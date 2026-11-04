# 环境盘点 — u-全意图

> 输入：各单元 [infrastructure-specification](../../construction/u5-design-gallery/infrastructure-design/infrastructure-specification.md)（u4/u5/u7 三份同口径：本机原生形态、无外部服务、环境=本机唯一、IaC 不适用）与 [cd-config](../deployment-pipeline/cd-config.md)（无远端 CD；发布=本地打包）。阶段 CONDITIONAL——零云设施，无供给动作；本文件盘点**本机即唯一环境**的全部资源位。

## 环境清单

| 资源位 | 状态（实测 2026-11-01） | 说明 |
|---|---|---|
| 主机环境 | macOS 27.0.1 / arm64 | 唯一环境（无 dev/staging/prod 分层，infra-spec `## Deployment` 环境行） |
| Swift 工具链 | Xcode 27.2 (27B52) + xcodegen 2.46.0 | `project.yml` 唯一事实源（ALWAYS 规则）；pbxproj/xcscheme 为生成物 |
| 质量工具链 | SwiftFormat 0.64.4 + SwiftLint 0.65.1 | 本地双栈门 A″/B 取值（[quality-gates](../../construction/ci-pipeline/quality-gates.md)） |
| 扩展工具链 | node v24.22.1 + pnpm 12.16.1 | `extension/` 局部 node_modules，与 Swift 工具链互不干涉（u7 infra-spec 共享资源表） |
| 签名身份 | `octok-dev`（钥匙串有效） | cd-config ③ codesign 取值；NemoLOOPDev/VelaDev 在位不启用 |
| 版本源 | git：HEAD `4cd7d73`、3 commits、**0 tags** | build.sh 版本号需无 tag 回退（project.yml `0.1.0`）；build 号=commit 数 |
| 数据目录 | `~/Library/Application Support/Curator/`（images/ 已建） | 数据在 /Applications 之外——recreate 重装不触数据（deployment-strategy） |
| 回环服务 | CaptureServer `bind(port: 0)` 随机端口 + ChannelDirectoryStore 落盘 | 无固定端口预留；唯一网络面为 127.0.0.1 回环 |
| 本地凭据 | pair.json（0600，SecRandom 32B，可重置） | Secrets Manager/Parameter Store 不适用（NFR7.11 本地形态） |
| 扩展产物 | `extension/.output/chrome-mv3/`（已构建） | 浏览器开发者模式装载，不入 DMG（cd-config 形态声明） |
| 安装位 | `/Applications/Curator.app` **未安装** | 首装由 Deployment Execution 执行 build.sh 完成 |

## 与云模板问题的映射（零适用项）

| AWS 模板问题 | 本项目裁决 |
|---|---|
| 各环境是否按 infra-spec 供给？ | 无供给动作——本机即环境，盘点+实测即验证 |
| VPC/子网/安全组/NACL？ | 不适用（零云网络；回环面见上表） |
| Secrets Manager/Parameter Store 注入？ | 不适用（pair.json 本地 0600） |
| 跨账户/跨 VPC 连通？ | 不适用（单机单用户） |

**结论**：环境已就绪，唯一待办 = `/Applications` 首装（属 Deployment Execution 范围，cd-config ⑤）。工具链逐项实测见 [validation-report](validation-report.md)。
