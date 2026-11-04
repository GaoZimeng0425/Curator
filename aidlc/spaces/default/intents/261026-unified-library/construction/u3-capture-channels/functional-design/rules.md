# 业务规则 — u3-capture-channels

> 输入：[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR2.2/2.3/2.6、FR3.1、FR7.1、NFR4/5/7）、[故事 stories](../../../inception/user-stories/stories.md)（US1.4/1.5/5.1）、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C2/C3/C4）、[U2 规则](../../u2-capture-core/functional-design/rules.md)（BR2.1/2.2/2.6/2.7 对接面）。

## source-of-truth

```yaml
rules:
  - id: BR3.1
    statement: 图片落盘原子写与不透明引用
    category: constraint
    applies_to: ImageStore.store
    trigger: 任一 store(bytes, suggestedExt)
    logic: 先校验 bytes 可解码（不可读/损坏 → 抛错，AC1.4.3 无半成品）→ 写同卷临时文件 → rename 原子入库（NFR4，不产生半写文件）→ 返回不透明 ImageFileRef；目录布局（original/thumbnails 两级）是 u3 内部实现，消费方禁止假设（C3 notes）
    violation: 半写文件残留或消费方解析 ref 内部结构 = 契约红灯
    source: FR2.6, NFR4, AC1.4.3
  - id: BR3.2
    statement: 缩略图收录时同步生成，失败回落原图（Q2=A）
    category: policy
    applies_to: ImageStore.store → ThumbnailGenerator
    trigger: store 原图落盘成功后（内联同步执行）
    logic: 生成缩略图（最长边 ≤ 560px）写 thumbnails/；生成或写盘失败 → store 仍成功，thumbnailFileURL 回落原图路径（渐进不阻断，NFR5）；读取时缩略图缺失/损坏同样回落原图，原图也缺失才 missing → 占位（FR7.1）
    violation: 缩略图失败导致 store 抛错/收录阻断 = 违反 Q2=A 与 NFR5；读取面抛错 = 违反 FR7.1
    source: Q2=A, NFR3, NFR5, FR7.1
  - id: BR3.3
    statement: 读取面永不抛错
    category: constraint
    applies_to: ImageStore.resolve / thumbnailFileURL
    trigger: 任一读取（u4 网格 / u5 瀑布流）
    logic: 文件在 → resolved(URL)；不在/不可达 → missing；不抛错、不触发补生成（缩略图只在 store 时生成一次，BR3.2）
    violation: 读取面抛错或同步补生成 = 消费方红灯
    source: FR7.1, AC1.4.2
  - id: BR3.4
    statement: 通道生命周期——token 启动期生成，目录原子写，退出即失效
    category: constraint
    applies_to: CaptureServer.start/stop
    trigger: 主应用启动/退出
    logic: 启动期生成 ≥128bit 随机 token → 绑定 127.0.0.1 随机端口（失败自动换端口，有限次重试）→ 成功则 {port, token, pid} 原子写入 App Group 容器 channel.json 并返回 running(目录)；端口耗尽/启动异常返回 degraded(reason)——目录不写、通道关闭，主应用进程内收录（面板/拖拽，进程内直调 C2）不受影响（NFR5）；退出时删除目录文件；只绑回环接口，绝不绑对外网卡
    violation: 绑非回环地址 / 退出后目录可被 stale 复用 / 通道失败阻断主应用 = 红灯
    source: unit-of-work 实现约束, ADR-002, NFR7
  - id: BR3.5
    statement: 每请求恒定时间鉴权
    category: constraint
    applies_to: CaptureServer（/capture 与 /health 同一中间层）
    trigger: 任一进入的 HTTP 请求
    logic: 无 X-Curator-Token 或与当次 token 不符 → 401（不区分「缺失/错误」防止探测）；比较恒定时间；/health 同样鉴权（200 ok / 401 bad-token，C4）
    violation: 未鉴权返回业务数据或鉴权信息可探测 = 红灯
    source: C4, AC5.1.2
  - id: BR3.6
    statement: 请求体边界——multipart 校验与限额
    category: constraint
    applies_to: CaptureServer /capture
    trigger: 任一 POST /capture
    logic: multipart 解析：payload 文本字段反序列化为 CapturePayload 失败 → 400；image 部分存在且 > 10MB → 413（超限读满即断，不落盘）；服务端单请求处理 ≤ 5s 为**硬预算**——每请求独立 Task + 5s 墙钟计时，超期即取消在途工作（取消点落在 upsert 之前：编排尚未写库，不产生半写条目）并返回 500 + Pulse 留痕（含取消原因）；C2 submit 抛错（C1 容器/store）→ 500 同样不吞错并留痕
    violation: 超限写盘 / 吞错返回伪 200 / 超期不取消拖满连接 = 红灯
    source: C4, Construction 护栏
  - id: BR3.7
    statement: 通道零业务——服务端只做转接
    category: constraint
    applies_to: CaptureServer /capture
    trigger: 任一合法 /capture
    logic: 解码 CaptureMultipart → 构造 CapturePayload（image 部分进 imageBytes）→ 单次调用 C2 submit（识别 BR2.1/判重 BR2.2/抓取 BR2.3/编排 BR2.6 全在 u2）→ CaptureOutcome.created → 200 {outcome: created, item}；existing → 200 {outcome: existing, item}；u3 服务端不复刻任何识别/判重逻辑
    violation: 通道内出现业务分支 = 单元越界红灯
    source: C2, C4, U2-W1
  - id: BR3.8
    statement: 扩展失败态即时呈现（Q1=A）——不排队不缓存不重试
    category: policy
    applies_to: ShareSubmission
    trigger: 分享提交时主应用未运行或通道不可达
    logic: 通道目录缺失/连接拒绝（含 stale 目录）→ appNotRunning：立即显示失败原因 +「打开 Curator」按钮（NSWorkspace 拉起主应用；拉起后由用户在主应用或重发分享手动完成收录，扩展不自动重发）；已连接但响应超 5s → channelUnreachable 同样即时失败；整个失败路径零队列、零缓存、零自动重试（AC5.1.2 同语义）
    violation: 任何排队/缓存/静默丢弃/自动重试 = Q1=A 红灯
    source: Q1=A, AC5.1.2, unit-of-work 实现约束
  - id: BR3.9
    statement: 分享载荷转换映射
    category: policy
    applies_to: ShareSubmission（BR3.9）
    trigger: 系统分享菜单送达分享项
    logic: URL 项 → CapturePayload(source: .url, value: URL)（suggestedType 留空，类型由服务端 BR2.1 识别；扩展侧预览用共源纯函数仅展示）；纯文本项 → 可解析为 URL 则按 url，否则 source: .name；图片文件项 → 读入 bytes → source: .imageData；多类型并存按 URL > 图片 > 文本 取第一个可转换项；无任何可转换项 → invalidItem 即时失败（不静默丢）；转换后单次 POST /capture（BR3.8）
    violation: 静默丢弃不支持项或扩展内做网络抓取（og:meta 属服务端 C2）= 红灯
    source: FR2.3, AC1.5.1
  - id: BR3.10
    statement: C4 扩展载荷字段（body/title/favicon）的处置与 C2 增补请求
    category: constraint
    applies_to: CaptureServer /capture → CaptureMultipart
    trigger: payload JSON 携带 C2 CapturePayload 之外的扩展文本字段（body/title/favicon，C4 文本字段清单）
    logic: C2 增补落地前：u3 服务端对这三个字段**解析后忽略**——暂存 CaptureMultipart、不报错（对齐 C1 versioning「消费方忽略未知字段」同构原则）、不进 C2 编排、Pulse debug 留痕；绝不私自解析入库（正文/标题属 C2 编排语义，u3 越界即错）。同时已向 C2 owner（u2）提出 additive 增补请求（见尾节）：body/title/faviconData 三个可选字段，语义为——body 直入 LibraryItem.body（US5.2 正文链路）；title 仅在抓取降级时作标题兜底（og:title 抓取成功仍以服务端为准）；favicon 仅在抓取降级时经 C3 挂点落盘。增补落地后字段按上述语义经 C2 编排进库，u3 仍零业务
    violation: u3 服务端私解析扩展字段入库 / 增补未落地即断言字段被消费 = 越界红灯
    source: C4, US5.2, AC5.2.1
```

## 规则摘要

| ID | 一句话 | 违反后果 |
|---|---|---|
| BR3.1 | store 先校验可解码，同卷临时文件 + rename 原子入库；ref 不透明、布局内部 | 半写文件/结构假设=红灯 |
| BR3.2 | 缩略图 store 时同步生成（≤560px）；失败 store 仍成功、读取回落原图 | 阻断收录/读取抛错=红灯 |
| BR3.3 | resolve/thumbnail 永不抛错；缺失走 missing → 占位 | 读取抛错=红灯 |
| BR3.4 | token 启动期生成；随机端口只绑回环；目录 App Group 原子写、退出删除；失败降级不影响主应用 | 对外绑定/stale 可用/阻断主应用=红灯 |
| BR3.5 | 每请求恒定时间鉴权；401 不区分缺失/错误 | 未鉴权响应=红灯 |
| BR3.6 | payload 坏→400；图片>10MB→413；5s 硬预算（独立 Task，超期取消在 upsert 前）→500；C2 异常→500 留痕不吞错 | 超限落盘/伪 200/超期不取消=红灯 |
| BR3.7 | 服务端只转接 C2 submit，零业务逻辑 | 通道内业务分支=越界红灯 |
| BR3.8 | 扩展失败即时呈现：原因 +「打开 Curator」；不排队不缓存不重试 | 排队/缓存/静默丢=红灯 |
| BR3.9 | URL→url、文本→可解析则 url 否则 name、图片→imageData；不可转换即时失败 | 静默丢/扩展抓网=红灯 |
| BR3.10 | C4 扩展字段（body/title/favicon）落地前解析后忽略不报错；已提 C2 additive 增补请求承接语义 | 私解析入库=越界红灯 |

## C2/C3/C4 增补落地与增补请求（owner=u2 / u3）

- **C2 additive 增补请求（本单元提出，owner=u2，开放项）**：请求 C2 CapturePayload 以可选字段增补 `body: String?`、`title: String?`、`faviconData: String?`，语义：body 存在时直入 LibraryItem.body（支撑 US5.2 扩展正文链路，AC5.2.1）；title 仅在 BR2.3 抓取降级时作标题兜底（降级标题 payload.title ?? URL host），抓取成功仍以 og:title 为准；faviconData 仅在抓取降级时经 C3 挂点落盘为 imageFileRef。均 additive（符合 C2 versioning），落地前 u3 服务端按 BR3.10 忽略这三字段。**建议增补在 u7 code-generation 前落地**（u7 popup 将携带 body/title/favicon 提交）。
- **C3 增补落地（吸收 U4 请求）**：U4 功能设计请求的只读面（resolve/thumbnail/libraryLocation）由本设计落地——ImageStore 同时符合 u2 侧 `ImageStoring`（写面：store(_ bytes: Data, suggestedExt: String) throws -> String）与 U4 注入位 `ImageReading`（只读面：resolve(_: String) -> URL? / thumbnailFileURL(for:) -> URL? / libraryLocation() -> URL?），形状映射见 entities.md ImageStore.store 约束（resolved(URL)↔URL、missing↔nil，符合边适配、内部一律 ImageResolution）；组合根以真实现替换 `PlaceholderImageReading`；C3 consumers 增补 `u4-gallery-ui`（只读：resolve/thumbnailFileURL/libraryLocation；写路径仍归 u2/u5）。additive、无 breaking。
- **C4 additive 增补请求（本单元提出）**：补文档化 `500 {description: 服务端处理失败（C1 容器/图片落盘错误/5s 预算超期取消）}`——C2 submit 的异常路径与预算超期需要明确响应（现状 401/400/413 不足以承载）；另把「/health 同样鉴权（200/401）」从契约隐含提为显式。均 additive。
