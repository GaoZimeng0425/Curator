# 功能设计问题 — u2-capture-core

填写说明：在每个问题的 `[Answer]:` 后写选项字母，或直接用一段话说明。`X. Other (please specify)` 表示自由补充。

## Q1. [契约] CaptureOutcome 形状回签（U1 评审 R-04 遗留）？

背景：契约 C2 文本写 `CaptureOutcome: created / existing` 两个 case；U1 预留实现用 `item + isExisting` 布尔编码同一语义。U2 是 C2 的 owner，开工即定稿。

A. 按契约文本——`created(LibraryItem) / existing(LibraryItem)` 两 case（消费方 switch 语义明确；U1 预留类型在 U2 落地时调整，u1 侧无其他消费方，改动零成本）
B. 沿用 U1 预留——`item + isExisting` 编码（少一层解包；需同步修订契约摘要文本）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q2. [编排] 元数据抓取时序与补抓策略？

背景：AC1.2.1 收录 URL 自动带标题；AC1.2.2 失败降级裸链接+提示「稍后可补抓」；AC1.2.3 手动补抓；NFR2 单条收录 ≤1 分钟；NFR5 降级不阻断。

A. 同步抓——Enter 后等最多 2s（客户端超时），成功带标题入库、失败降级裸链接；手动补抓入口常备（收录永不超 2s 等待，流程直观）
B. 异步补——Enter 立即入库裸链接（面板瞬间消失），后台抓到再更新条目；手动补抓兜底（收录零网络等待，但列表里会先出现无标题条目）
C. 尚未明确
X. Other (please specify)

[Answer]: A

## Q3. [网络] 元数据抓取范围（NFR7 豁免面的边界）？

背景：U2 实现约束「网络仅 GET；NFR7 白名单」。收录 URL 不可预知，白名单无法按域名枚举——需定「一次收录允许发哪些 GET」。

A. 仅目标 URL 的 HTML——一次 GET 拿 HTML 解析 og:title/og:site_name，不加载页面内任何资源（图标/头像暂不拉，最克制）
B. 目标 HTML + favicon——HTML 之外允许一次 favicon GET（条目可带站点图标，视觉更好，多一次网络往返）
C. 尚未明确
X. Other (please specify)

[Answer]: B

## Consolidated Summary Confirmation

- **CaptureOutcome 按契约文本定稿**：`created(LibraryItem) / existing(LibraryItem)` 两 case（U1 预留的 item+isExisting 在 U2 落地时调整，u1 无其他消费方）。
- **同步抓 + 手动补抓**：Enter 后最多等 2s，成功带标题入库、失败降级裸链接（内联提示可补抓）；手动补抓入口常备；收录永不超 2s 等待。
- **抓取范围 HTML + favicon**：一次收录允许两类 GET——目标 URL 的 HTML（解析 og:title/og:site_name）+ 一次 favicon GET（站点图标）；不加载页面内其他资源。

Does this all look correct before I generate the artifact?

- Looks correct
- Request changes

[Answer]: Looks correct
