# 基础设施规格 — u4-gallery-ui

> 输入：[逻辑组件 logical-components](../nfr-design/logical-components.md)、[组件目录 components](../../../inception/domain-design/components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)。本地 macOS 单机应用：无云设施、无部署环境（团队规则 `## Deployment`）；规格按本机形态填表。

## Deployment

| Facet | Choice | Rationale |
|---|---|---|
| 计算模型 | 本机原生应用（SwiftUI app bundle） | 单人使用、本地性 NFR7 |
| 网络拓扑 | 无服务端；仅客户端出网豁免面（U2 抓取/既有头像） | NFR7 |
| 存储策略 | SwiftData 单容器（U1）+ ImageStore 库目录（U3，经 C3 只读面消费） | ADR-001/ADR-003 |
| 环境 | 本机唯一（无 dev/staging/prod） | team.md Deployment |
| IaC | 不适用（无基础设施可代码化；构建配置 project.yml 即唯一事实源） | ALWAYS 规则 |
| 资源配给 | 不适用（桌面应用按需占用） | — |

## Infrastructure Services

| Service | Role | Configuration | Notes |
|---|---|---|---|
| （无外部服务） | — | — | 全部能力为进程内组件（见 logical-components 十组件） |

## Shared Infrastructure

| Shared Resource | Owner Unit | Consumer Units | Access Boundary |
|---|---|---|---|
| SwiftData 单容器 | u1 | u2/u4/u5/u6 | C1 端口（snapshot/find/mark/upsert + 纯函数查询） |
| ImageStore 库目录 | u3 | u2（写）/u4（只读增补请求：resolve/thumbnail/libraryLocation）/u5 | C3 端口；**u4 消费授权为挂起增补**（owner=u3）——落地前 U4 以协议注入位设计 |
| Pulse 日志库 | u1 | u4（错误留痕沿记录器协议） | 记录器协议注入 |
