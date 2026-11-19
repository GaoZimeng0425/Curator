# 环境盘点 — bilibili-capture

> 输入：[cd-config](../deployment-pipeline/cd-config.md)（本地打包流水线、无远端 CD）。本意图三单元无 infrastructure-design（feature 面零新增基础设施）——按阶段规则「只对存在的证据设计」与 project.md 先例（「本机即唯一环境」解读，2026-11-01 learned），盘点落本机工具链实测快照。

## 形态声明

无云端环境可供给（Curator 为本地 macOS 单机应用，CodeKB `business-overview.md`：单人使用、本地文件树、无云端；仓库零 IaC）。AWS 模板问题（VPC/子网/Secrets Manager/跨账号）**全部映射为不适用**。

## App-target 工具链（2026-11-19 实测）

| 组件 | 版本 | 角色 |
|---|---|---|
| macOS | 27.2（arm64） | 唯一运行环境 |
| Xcode | 27.2（Build 27B52） | 构建/归档（Swift 6.0 严格并发） |
| XcodeGen | 2.47.0 | 工程生成（project.yml 唯一事实来源） |
| SwiftFormat | 0.64.7 | 门 C 格式 |
| SwiftLint | 0.65.1 | 门 D 静态检查 |
| Git | 2.54.0（Apple Git-157） | 版本基线（本地库，无远端） |

- 自签证书：octok-dev（codesign ③ 步既有依赖，本意图未触碰）。
- 出网面：api.bilibili.com view API（GET 无鉴权，C3 契约）+ pic 封面 https 升级——全部经 MetadataFetcher GET 原语族收口（NFR-S1）。

## Extension 侧（本意图零触碰）

node/npm 工具链归 build.sh 自有环境（门 A′ wxt+tsc / 门 A″ vitest+coverage / 门 C prettier / 门 D eslint）；本意图未改 extension 任何文件，其环境健康由发布门自然复检。

## 版本取值约束

版本=最后一个 git tag（无 tag 回退 0.1.0）、build 号=commit 数（team.md `## Deployment` 既有口径）。

## 漂移口径

一次性实测快照（非漂移检测）——无云端可漂移；本机漂移面=工具链升级，留待 build.sh 每次发布的前置门自然复检（project.md 2026-11-01 learned 先例）。
