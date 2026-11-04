# 基础设施规格 — u7-browser-extension

> 输入：[逻辑组件 logical-components](../nfr-design/logical-components.md)、[组件目录 components](../../../inception/domain-design/components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)。本地 macOS 单机应用 + 独立浏览器扩展（同仓双栈）；规格按本机形态填表。

## Deployment

| Facet | Choice | Rationale |
|---|---|---|
| 计算模型 | 本机原生应用（SwiftUI）+ Chromium 扩展（wxt MV3，`extension/` 目录独立 npm 构建，Chrome 开发者模式加载已解压） | 单人使用、本地性 NFR7；unit-of-work U7「独立构建（浏览器加载）」 |
| 网络拓扑 | 无服务端；扩展出网仅 127.0.0.1 回环（favicon 抓取唯一豁免） | NFR7.10 |
| 存储策略 | SwiftData 单容器 + ImageStore 目录 + **pair.json（新，0600）**；扩展侧 chrome.storage.local（配对态） | ADR-001/003、NFR7.11 |
| 环境 | 本机唯一 | team.md Deployment |
| IaC | 不适用（Swift 侧 project.yml 唯一事实源；扩展侧 wxt.config.ts+package.json） | ALWAYS 规则 |
| 资源配给 | 不适用 | — |

## Infrastructure Services

| Service | Role | Configuration | Notes |
|---|---|---|---|
| （无外部服务） | — | — | 全部进程内/浏览器内组件（EC-1..6 + SC-1..4） |

## Shared Infrastructure

| Shared Resource | Owner Unit | Consumer Units | Access Boundary |
|---|---|---|---|
| SwiftData 单容器 | u1 | u2/u4/u5/u6（**u7 仅经 C4→C2 间接写入**——扩展自身零直接 C1/C2 依赖） | C1/C2 端口 |
| CaptureServer 回环服务 | u3 | ShareExtension/u7（u7 经 pairToken 双凭据） | C4 端口 |
| Pulse 日志库 | u1 | u7（Swift 侧顺带改动的错误留痕沿记录器协议；**日志不含 pairToken**） | 记录器协议注入 |
| npm 工具链 | u7（新） | 仅 u7（extension/ 局部 node_modules，gitignore） | 与 Swift 工具链互不干涉 |
