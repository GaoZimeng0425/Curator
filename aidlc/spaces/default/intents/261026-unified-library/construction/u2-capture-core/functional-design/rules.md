# 业务规则 — u2-capture-core

> 输入：[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR2.x、FR7.3、NFR2/5/7）、[故事 stories](../../../inception/user-stories/stories.md)（US1.x）、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C1/C2）、[U1 规则](../../u1-library-core/functional-design/rules.md)（BR1.x 复用）。

## source-of-truth

```yaml
rules:
  - id: BR2.1
    statement: 类型识别优先级与启发式
    category: policy
    applies_to: CaptureTypeInference
    trigger: 任一 submit(payload)
    logic: IF suggestedType 存在 THEN 用之；ELSE IF source=url 且命中视频域名清单 THEN videoLink；ELSE IF source=url THEN article；ELSE IF source=imageData THEN designImage；ELSE（source=name）techStack
    violation: 识别仅预填可改（AC1.1.2），无失败态；纯函数直测
    source: FR2.1
  - id: BR2.2
    statement: 判重一律经 C1 find（只读），命中即 existing
    category: constraint
    applies_to: CaptureService.submit
    trigger: source=url 或 source=name 的收录
    logic: IF C1 find(canonicalKey) 命中 THEN 返回 existing(既有条目)（url 类调用方按 FR2.5 跳转；name 类同名重录同样判重——U1 BR1.2 合成 key 语义）；命中路径不发任何网络请求；未命中进入抓取/建库
    violation: 同 key 重复条目 = 契约红灯（用例钉死）
    source: FR2.5, AC1.3.1, U1-BR1.2
  - id: BR2.3
    statement: 同步抓取窗口与降级
    category: policy
    applies_to: CaptureService.submit → MetadataFetcher.fetch
    trigger: source=url 且 find 未命中
    logic: IF 2s 内抓取成功 THEN og:title/og:site_name 入库（sourceSite 字段）→ created(item, metadataDegraded: false)；ELSE（超时/网络断/站点拒绝）降级裸链接（title=URL host）→ created(item, metadataDegraded: true)，收录不阻断
    violation: 等待超 2s 或失败阻断收录 = 违反 NFR2/NFR5
    source: FR2.4, AC1.2.1, AC1.2.2
  - id: BR2.4
    statement: 手动补抓经 C1 upsert 更新
    category: policy
    applies_to: CaptureService.refetch
    trigger: 用户对裸链接条目触发补抓（AC1.2.3）
    logic: fetch 同边界（BR2.5）→ 成功则构造补全后的 LibraryItem 并 C1 upsert（U1 BR1.1/BR1.4 归并语义：tags 并集、不可变字段不动）→ updated(item)；失败则条目不变 → unchanged(reason)
    violation: 补抓半写/吞错 = 违反 Construction 护栏
    source: FR2.4, AC1.2.3
  - id: BR2.5
    statement: 网络豁免边界与 favicon 持久化路径
    category: constraint
    applies_to: MetadataFetcher.fetch
    trigger: 任一 fetch（收录/补抓）
    logic: 每次至多两个原始 GET——目标 HTML + 一次 favicon（重定向跟随属同一请求跳转链，不另计）；各 2s 超时；不加载页面其他资源、不 POST；faviconData 持久化经 C3 ImageStoring 挂点（→ imageFileRef，U3 实现）；U3 就绪前 favicon 仅随 FetchedMetadata 返回内存（面板即时预览），不持久化
    violation: 第三个原始 GET 或非 GET = 违反 NFR7（mock session 断言）；本单元私自写盘 = 越界 U3
    source: NFR7, FR2.4
  - id: BR2.6
    statement: 编排顺序（upsert 恰一次）
    category: constraint
    applies_to: CaptureService.submit
    trigger: 任一 submit
    logic: 类型识别（BR2.1）→ C1 find 只读判重（BR2.2，命中即返 existing）→（url 未命中）同步抓取（BR2.3）→ C1 upsert 写入恰一次 → created；name/imageData 来源跳过抓取但同样先 find 后 upsert；U1 端口异常上抛 + 记录器留痕
    violation: 先 upsert 后抓取（双写/裸条目先落库）= 编排红灯；吞错违反护栏
    source: FR2.4, FR2.5, FR2.7
  - id: BR2.7
    statement: 图片载荷编排挂点
    category: constraint
    applies_to: CaptureService.submit（source=imageData）
    trigger: 拖拽/扩展图片收录（US1.4 编排侧）
    logic: 识别 designImage → 建 CaptureDraft → C3 ImageStoring 挂点落盘（U3 实现）→ C1 upsert 落库；挂点报错（不可读/损坏）上抛，不产生半成品条目；本单元不做任何文件写入
    violation: 编排内私自写盘或半成品条目 = 越界 + 违反 FR7.3
    source: FR2.2, FR2.6, AC1.4.3
```

## 规则摘要

| ID | 一句话 | 违反后果 |
|---|---|---|
| BR2.1 | 类型识别：suggestedType 优先，URL 启发式（视频域名清单→videoLink，否则 article），imageData→设计图，name→技术栈 | 可改无失败态 |
| BR2.2 | 判重一律 C1 find 只读；url 与 name 来源都判重；命中即 existing 零网络 | 重复条目=红灯 |
| BR2.3 | URL 未命中同步抓 ≤2s；成功带标题/sourceSite，失败降级裸链接（metadataDegraded） | 超 2s/阻断=NFR2/5 红灯 |
| BR2.4 | 补抓同边界 fetch → 成功经 C1 upsert 归并更新，失败条目不变 | 半写/吞错=护栏红灯 |
| BR2.5 | 每次至多两个原始 GET（HTML+favicon，重定向跳转链不另计）；favicon 经 C3 挂点持久化 | 第三 GET= NFR7 红灯 |
| BR2.6 | 顺序：识别→find 判重→（抓取）→upsert 恰一次；错误上抛留痕 | 双写/吞错=红灯 |
| BR2.7 | 图片只编排不写盘；挂点报错不产半成品 | 越界/半成品=红灯 |

## C1 增补请求（开放项，owner=u1）

`metadataDegraded` 需持久化才能支撑补抓入口判定（AC1.2.3）与内联提示（AC1.2.2）。请求 C1 以 **additive 可选字段** 增补 `LibraryItem.metadataDegraded: Bool?`（默认 nil 视为 false；符合 C1 versioning「新增字段一律可选」）。增补落地前，补抓入口对所有 url 类条目开放（不以降级标记过滤）。
