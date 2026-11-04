# 安全需求 — u2-capture-core

> 输入：[功能规格 functional-spec](../functional-design/functional-spec.md)、[规则 rules](../functional-design/rules.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)、CodeKB [technology-stack](../../../codekb/Curator/technology-stack.md)。U2 kind=library：按 `produces_kinds` 只产安全需求与技术栈决策；性能口径（各 2s 超时，本阶段 Q1=B 定稿）记入技术栈决策。

## 认证与授权

本地单用户应用，无认证/授权面。本单元是 **U2 侧唯一出网点**：MetadataFetcher 的 GET 请求即 NFR7 豁免面中「收录元数据抓取（FR2.4）」的全部内容；NFR7 豁免面另含既有头像拉取（Kingfisher，U3/U4 侧，非本单元）；本单元不持有任何凭据/token（U3 的 C4 token 与本单元无关）。

## 数据保护

| ID | 需求 | 追溯 |
|---|---|---|
| NFR7.3 | 出网仅限收录/补抓时的**两个原始 GET**（目标 HTML + favicon），各 2s **请求级超时**（`timeoutIntervalForRequest` 语义，滴流响应同样被截断——保证 fetch 步骤 ≈4s 上界成立）；HTML 响应上限 8MB、favicon 上限 1MB，超限按失败降级；不 POST、不加载页面其他资源、不执行页面脚本；HTML 仅做字符串级 og:meta/title 解析，不渲染 | NFR7、FR2.4 |
| NFR7.4 | 抓取的 title/siteName/favicon 作为不可信输入处理：只拼接进 searchText（U1 BR3.1 无解析语义）；不解析 HTML 结构、不求值属性 | NFR7（u1 security-requirements 输入校验原则延续） |

## 网络面威胁考量

- **SSRF 面（本地单机语境）**：收录 URL 由用户自己提交（面板粘贴/拖拽/扩展）——攻击者即用户本人，无跨信任边界；不做内网地址黑名单（过度设计）。扩展（U7）提交的 URL 仍以用户浏览器上下文为信任根。
- **重定向**：跟随系统 URLSession 默认跳转链（同一请求），不额外放行新请求（NFR7.3 的「两个原始 GET」计数口径：重定向跳转属同一请求）。
- **大响应**：HTML 响应上限 8MB、favicon 上限 1MB——任一超限按失败降级，不整块载入内存（DoS 面对两个 GET 同样收敛；解析只需 head 区 og:meta）。
- **超时口径（Q1=B）**：HTML 与 favicon GET 各自 2s 超时，fetch 步骤串行最坏约 4s；此口径**取代**功能设计 BR2.3「2s 内成功」表述（功能设计已冻结，以本文件为当前口径）；NFR2 单条收录 ≤1 分钟不受影响。

## 合规

无外部合规约束（本地单机；NFR7 本地性——抓取目标为用户主动收录的公开页面）。
