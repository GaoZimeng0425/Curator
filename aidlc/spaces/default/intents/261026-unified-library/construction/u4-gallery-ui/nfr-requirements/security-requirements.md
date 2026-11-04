# 安全需求 — u4-gallery-ui

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。ui 类型安全面：本地呈现层。

## 认证与授权

本地单用户应用，无认证/授权面。U4 **零网络能力**（头像/图标拉取的 Kingfisher 既有用途属既有头像豁免——NFR7 原文明示；U4 新增取数一律经 C1/C2/C3 端口，不自建网络）。

## 数据保护

| ID | 需求 | 追溯 |
|---|---|---|
| NFR7.5 | U4 自有代码零网络 import（既有 Kingfisher 头像点除外）；新取数面仅端口（C1 查询/C2 submit·refetch/C3 只读增补面） | NFR7 |
| NFR7.6 | 呈现层不做内容解析求值：文章正文 body 以纯文本/属性文本渲染，不加载远程资源、不渲染 HTML（防注入面零） | NFR7、FR7.x |

## 输入校验与威胁考量

- **搜索/筛选输入**：纯文本进入 U1 纯函数查询（无解析语义）；超长输入按 UI 截断呈现。
- **拖拽载荷**：onDrop 只接受 URL/Data 图片两类 UTI，其余静默忽略；载荷全部经 C2 submit（U2 侧已按不可信输入处理）。
- **不可信内容渲染**：title/note 等以 Text 渲染（SwiftUI 文本无脚本面）；超长截断省略（AC2.5.3）兼作渲染防护。
- **不适用面**：XSS（无 Web 视图）、路径操作（「访达中显示」走 C3 只读定位，不做路径拼接）。

## 合规

无外部合规约束（本地单机）；维持既有结论。
