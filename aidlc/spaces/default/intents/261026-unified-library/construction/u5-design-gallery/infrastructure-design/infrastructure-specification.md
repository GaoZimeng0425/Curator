# 基础设施规格 — u5-design-gallery

> 输入：[逻辑组件 logical-components](../nfr-design/logical-components.md)、[组件目录 components](../../../inception/domain-design/components.md)、[功能规格 functional-spec](../functional-design/functional-spec.md)。本地 macOS 单机应用：无云设施、无部署环境（团队规则 `## Deployment`）；规格按本机形态填表。

## Deployment

| Facet | Choice | Rationale |
|---|---|---|
| 计算模型 | 本机原生应用（SwiftUI app bundle，u5 组件嵌入主应用 target） | 单人使用、本地性 NFR7 |
| 网络拓扑 | 无服务端；u5 零网络面（无监听/无出网） | NFR7、u5 nfr-requirements 裁定 |
| 存储策略 | SwiftData 单容器（C1 读+upsert）+ ImageStore 库目录（C3 只读，**已落地无挂起**） | ADR-001/ADR-003 |
| 环境 | 本机唯一（无 dev/staging/prod） | team.md Deployment |
| IaC | 不适用（构建配置 project.yml 唯一事实源） | ALWAYS 规则 |
| 资源配给 | 不适用（桌面应用按需占用） | — |

## Infrastructure Services

| Service | Role | Configuration | Notes |
|---|---|---|---|
| （无外部服务） | — | — | 全部能力为进程内组件（logical-components 五件） |

## Shared Infrastructure

> Consumer Units 列记**全量既有消费方**（与 contract-summary 口径一致），括注本单元新增用法。

| Shared Resource | Owner Unit | Consumer Units | Access Boundary |
|---|---|---|---|
| SwiftData 单容器 | u1 | u2/u4/u5/u6（u5 用 snapshot/find/upsert——批量打标签走 upsert 命中 appendTags 并集） | C1 端口 |
| ImageStore 库目录 | u3 | u2（写）/u4/u5（只读：resolve/thumbnailFileURL/libraryLocation） | C3 端口——u3 已落地真实现并注入组合根，u5 直接消费无挂起接缝 |
| Pulse 日志库 | u1 | u1/u2/u3/u5（u5 新增：BatchTagRunner 失败留痕沿记录器协议） | 记录器协议注入 |
| Kingfisher 图片加载 | 既有依赖 | u4/u5（u5 新增：KFImage fileURL 本地通道用于瀑布流缩略与大图） | 既有单点依赖扩展使用点，零新增 |
