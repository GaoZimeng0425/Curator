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
- **口径修订（2026-11-04，用户裁决=代码为准）**：实战调松——请求级 `timeoutIntervalForRequest` 2s→**8s**、资源级 `timeoutIntervalForResource`（新增显式设定）**15s**；实现基准 `Curator/Capture/MetadataFetcher.swift`（LogoStore 同口径 8s）。本修订取代上条 2s/4s 数值与 NFR7.3 行内「各 2s」表述；NFR7.3 其余约束（仅两个原始 GET、HTML 8MB / favicon 1MB 上限、不 POST、不执行脚本）不变，NFR2 单条收录 ≤1 分钟不受影响。
- **出网面扩展（2026-11-04，GitHub 录入增强）**：`github.com/{owner}/{repo}` URL 走 API 分支——`api.github.com` 上**恰好三个 GET**（repo 元数据 JSON / README base64 信封 / favicon），仍 GET-only、无凭据、经同一 `get()` 收口（重定向封顶与字节上限同口径：JSON 1MB / README 2MB）；README 与 favicon 失败各自独立降级，API 整体失败回落通用 HTML 路径（行为不劣于现状）。正文（README markdown）作为**不可信输入**处理：只原文落 body 字段，不解析不求值（NFR7.4 延续）；未认证限额 60 req/h/IP 对单人收录场景余量充足。

## 合规

无外部合规约束（本地单机；NFR7 本地性——抓取目标为用户主动收录的公开页面）。
