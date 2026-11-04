# 契约汇总 — Curator 统一资料库

> 输入：[单元定义](../units-generation/unit-of-work.md)、[依赖 DAG](../units-generation/unit-of-work-dependency.md)、[组件目录](../domain-design/components.md)、[需求](../requirements-analysis/requirements.md)、本阶段问答 Q1-Q2（端口协议注入 / multipart 传图）。DAG 每条边一个候选契约；外部消费面（本地 HTTP）单列。

## 契约总表

| # | Provider Unit | Consumer | Mechanism | Owner |
|---|---|---|---|---|
| C1 | u1-library-core | u2 / u4 / u5 / u6 | Swift 端口协议（shared schema：实体形状 + store 协议） | u1 |
| C2 | u2-capture-core | u3 / u4 | Swift 端口协议（CaptureSubmitting） | u2 |
| C3 | u3-capture-channels | u2 / u5 | Swift 端口协议（ImageStoring） | u3 |
| C4 | u3-capture-channels | External: u7-browser-extension、ShareExtension 进程 | 本地 HTTP REST（POST /capture，multipart） | u3 |

## C1 内容核心端口（u1 ↔ 消费单元）

```yaml
contract: C1-library-core-port
shape: shared-schema
provider: u1-library-core
consumers: [u2-capture-core, u4-gallery-ui, u5-design-gallery, u6-migration]
versioning: v1 内禁止 breaking；新增字段一律可选（消费方忽略未知字段）
schema:
  LibraryItem:
    canonicalKey: string          # 唯一标识（URLNormalizer 语义，ADR-004）
    type: enum[product, techStack, designImage, article, videoLink]
    title: string
    purpose: string?              # 一句话用途（技术栈等；领域评审 R-01 补）
    url: string?
    capturedAt: date
    tags: [string]
    sourceSite: string?
    comboItems: [string]?         # 技术栈组合
    body: string?                 # 文章正文（经扩展）
    imageFileRef: string?         # ImageStore 引用
    origin: enum[manual, report, extension, share]
  protocols:
    ItemStoring:
      find: "(canonicalKey) -> LibraryItem?"         # 判重查询
      upsert: "(LibraryItem) -> UpsertResult"        # created | existing(key)
      snapshot: "() -> [LibraryItem]"                # @Observable 快照（含派生 searchText）
    UserMarking:
      mark: "(canonicalKey, UserMarkChange) -> Void" # 状态/收藏/笔记/已阅（v0.1 语义）
    LibraryQuerying: "纯函数（[LibraryItem], UserMark 快照, Query) -> [LibraryItem]"
  errors:
    upsert: 同 key 返回 existing（不抛错）；容器错误抛 LibraryError（调用方决定呈现）
  testing: 全部可 inMemory 容器测试（ALWAYS 规则）
```

## C2 收录编排端口（u2 ↔ u3/u4）

```yaml
contract: C2-capture-port
shape: shared-schema
provider: u2-capture-core
consumers: [u3-capture-channels, u4-gallery-ui]
versioning: v1 内禁止 breaking；新增可选字段安全
schema:
  CapturePayload:
    source: enum[url, imageData, name]
    value: string                  # URL / 名称（imageData 走 image bytes 参数）
    imageBytes: binary?            # 拖拽/扩展图片
    suggestedType: enum[五类]?      # 调用方已知类型时直传（扩展识别结果）
    note: string?
    tags: [string]
    comboItems: [string]?          # 技术栈面板变体
    purpose: string?
  protocols:
    CaptureSubmitting:
      submit: "(CapturePayload) -> CaptureOutcome"
  CaptureOutcome:
    created: LibraryItem
    existing: LibraryItem          # 判重命中（FR2.5）——调用方跳转呈现
    degradedMetadata: bool         # 元数据抓取失败降级裸链接（FR2.4）
  errors: 图片不可读 → invalidImage（调用方保留输入）；编排内部错误抛 CaptureError
  dependencies: 经 C3 端口取 ImageStoring；经 C1 端口取 ItemStoring/元数据抓取器接口（MetadataFetching，u2 自有，失败返回 nil）
```

## C3 图片存储端口（u3 提供，u2/u5 消费）

```yaml
contract: C3-image-port
shape: shared-schema
provider: u3-capture-channels   # ImageStore 组件归属 u3 单元
consumers: [u2-capture-core, u5-design-gallery]
versioning: v1 内禁止 breaking
schema:
  protocols:
    ImageStoring:
      store: "(bytes, suggestedExt) -> ImageFileRef"   # 复制入库目录，原子写（NFR4）
      resolve: "(ImageFileRef) -> ImageResolution"      # path | missing（占位，不抛错 FR7.1）
      thumbnail: "(ImageFileRef) -> ImageResolution"    # 缩略图（渐进加载 NFR3）
  notes: ref 为不透明字符串；目录布局是 u3 内部实现，不得被消费方假设
```

## C4 本地收录 HTTP 协议（u3 ↔ 扩展/分享，ADR-002）

```yaml
contract: C4-capture-http
shape: openapi
provider: u3-capture-channels
consumers: [u7-browser-extension, ShareExtension(进程外)]
base: http://127.0.0.1:{randomPort}   # 端口与 token 由主应用启动期生成；扩展经配对流程注入
auth: header X-Curator-Token
versioning: v1 冻结（破坏性变更需主应用与扩展同仓同步升级）
paths:
  /capture:
    post:
      summary: 提交一条收录
      requestBody:
        contentType: multipart/form-data   # Q2=B
        fields:
          payload: json(CapturePayloadJSON) # text 字段：source/value/suggestedType/note/tags/body(正文)/title/favicon
          image: binary?                    # 图片文件部分（可选）
      responses:
        "200": { schema: { outcome: created,  item: LibraryItem } }
        "200-existing": { schema: { outcome: existing, item: LibraryItem } }
        "401": { description: token 无效/缺失 }
        "400": { description: payload 不合法 }
        "413": { description: 图片超限（上限 10MB） }
  /health:
    get: { summary: 连通性探测（popup 打开时）, responses: { "200": ok, "401": bad-token } }
timeouts: 服务端处理 ≤ 5s；客户端（popup）2s 超时即失败态（M5），不排队不重试（AC5.1.2）
rate: 无需限流（本机回环 + token）
```

## 契约所有权规则

- 每份契约由 Owner 单元独占演进；改动先改契约（含测试），再改实现。
- v1 内禁止 breaking；新增字段一律可选，消费方忽略未知字段。
- C4 的 token/端口生命周期归 u3；配对（扩展拿到 token 的设置流程）在 u7 的 Functional Design 细化。
- Swift 端口协议（C1-C3）以协议 + inMemory mock 落地；各消费单元先用 mock 并行开发（Q1=A，同时落地单元评审 R-01 的接缝处置）。

## 开放问题

| 契约 | 问题 | 阻塞 |
|---|---|---|
| C4 | 扩展配对流程的具体交互（token 如何进扩展：手动粘贴 vs 深链） | u7 功能设计阶段定，不阻塞并行开发（mock token） |
| C1 | searchText 预计算的精确命中字段集（名称/用途/标签/URL 已定，正文是否入索引） | u1 功能设计阶段定（千条量级性能预算内） |
