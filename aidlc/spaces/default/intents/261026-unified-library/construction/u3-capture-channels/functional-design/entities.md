# 实体 — u3-capture-channels

> 输入：[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)、[故事映射 story-map](../../../inception/units-generation/unit-of-work-story-map.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)（FR2.2/2.3/2.6、FR3.1、FR7.1、NFR4/5/7）、[故事 stories](../../../inception/user-stories/stories.md)（US1.4/1.5/5.1）、[组件目录 components](../../../inception/domain-design/components.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)（C3/C4）。U3 kind=library；网络面 = 回环监听（CaptureServer）+ 扩展进程回环 POST（NFR7 不涉及出网）。

## source-of-truth

```yaml
entities:
  - name: ImageFileRef
    kind: value-object
    description: C3 的不透明图片引用（对消费方是字符串；u3 内部形如 <uuid>.<ext>）
    attributes:
      - {name: raw, type: string, required: true, constraints: "消费方不得解析其内部结构（C3 notes）"}
  - name: ImageResolution
    kind: value-object
    description: 读取面统一返回（FR7.1：缺失走占位，不抛错）
    attributes:
      - {name: resolved, type: "case(URL)"}
      - {name: missing, type: "case"}
    constraints: ["thumbnail 缺失/损坏时回落原图（BR3.2）；原图也缺失才 missing → 占位"]
  - name: ImageStore
    kind: service
    description: C3 实现者：图片复制入库 + 原子写 + 收录时同步缩略图（Q2=A）；目录布局是 u3 内部实现
    attributes:
      - {name: store, type: "(bytes, suggestedExt) throws -> ImageFileRef", constraints: "校验可解码 → 临时文件 → 同卷 rename（NFR4 原子写）；写原图成功后同步生成缩略图，缩略图失败不影响 store 成功（BR3.2）。协议符合形状钉死：符合 u2 侧 ImageStoring（store(_ bytes: Data, suggestedExt: String) throws -> String，返回值即 ref.raw）；符合 u4 侧 ImageReading（resolve(_ imageFileRef: String) -> URL? / thumbnailFileURL(for imageFileRef: String) -> URL? / libraryLocation() -> URL?，映射 resolved(URL)↔URL、missing↔nil）——符合边做形状适配，内部读取路径一律用 ImageResolution，不在内部散布可选 URL"}
      - {name: resolve, type: "(ImageFileRef) -> ImageResolution"}
      - {name: thumbnailFileURL, type: "(ImageFileRef) -> ImageResolution"}
      - {name: libraryLocation, type: "() -> URL?", constraints: "「在访达中显示库目录」定位（FR7.1/AC2.5.2）"}
  - name: ThumbnailGenerator
    kind: internal-service
    description: 缩略图生成（AppKit 解码重绘）；store 内联调用，无独立生命周期
    attributes:
      - {name: generate, type: "(bytes) -> Data?", constraints: "最长边 ≤ 560px（280pt 列宽 @2x，对齐 DESIGN v5 瀑布流）；解码失败返回 nil（回落原图，不抛错）"}
  - name: CaptureToken
    kind: value-object
    description: 启动期生成的通道准入凭据（unit-of-work 实现约束）
    attributes:
      - {name: value, type: string, required: true, constraints: "每次启动重新随机生成（≥128bit 熵）；比较用恒定时间防时序侧信道"}
  - name: ChannelDirectory
    kind: value-object
    description: 通道目录：主应用启动时原子写入 App Group 共享容器的 channel.json（port/token/pid），ShareExtension 每次唤起现读、不缓存
    attributes:
      - {name: port, type: int, required: true}
      - {name: token, type: string, required: true}
      - {name: pid, type: int, required: true, constraints: "扩展可用 pid 判主应用存活的辅助信号；判定失败的唯一依据是提交结果本身"}
    constraints: ["token 是通道准入凭据而非进程级安全边界（本机同用户进程理论可读共享容器）；实际边界 = 回环接口 + 本机文件权限（ADR-002 本地信任模型）"]
  - name: CaptureServer
    kind: service
    description: C4 实现者：127.0.0.1 随机端口 HTTP 服务；零业务逻辑（识别/判重/抓取全在 C2 编排）
    attributes:
      - {name: start, type: "() -> CaptureServerStartResult", constraints: "随机端口绑定失败自动换端口重试（有限次）；结果显式承载 degraded 终态（见 CaptureServerStartResult），不抛错不返回半成品目录"}
      - {name: stop, type: "()"}
      - {name: routes, type: "POST /capture + GET /health", constraints: "服务端处理 ≤ 5s 硬预算（BR3.6）"}
  - name: CaptureServerStartResult
    kind: value-object
    description: 启动结果两态（承载 W3 状态机的 running/degraded 终态）
    attributes:
      - {name: running, type: "case(ChannelDirectory)"}
      - {name: degraded, type: "case(reason: String)", constraints: "目录不写、通道关闭；主应用进程内收录不受影响（NFR5）——与 BR3.4 一致"}
  - name: CaptureMultipart
    kind: internal-value
    description: /capture 请求体的中间形态：multipart 解码 → CapturePayload（C2 形状）再交 C2 submit；C4 扩展文本字段暂存于此
    attributes:
      - {name: payload, type: CapturePayload, required: true, constraints: "payload 文本字段反序列化失败 → 400（BR3.6）"}
      - {name: imageBytes, type: binary, required: false, constraints: ">10MB → 413（C4）"}
      - {name: body, type: string, required: false, constraints: "C4 扩展字段（正文）——处置见 BR3.10：C2 增补落地前忽略不报错"}
      - {name: title, type: string, required: false, constraints: "C4 扩展字段（预取标题）——处置见 BR3.10"}
      - {name: favicon, type: string, required: false, constraints: "C4 扩展字段（favicon 数据/URL）——处置见 BR3.10"}
  - name: ShareSubmission
    kind: orchestrator
    description: ShareExtension 进程内的提交编排：载荷转换（BR3.9）→ 读通道目录 → 单次 POST → 结果/失败态（Q1=A）
    attributes:
      - {name: submitSharedItem, type: "(NSItemProvider 项) async -> ShareResult"}
    constraints: ["单次尝试、不排队、不缓存、不自动重试（AC5.1.2 同语义）；类型预览复用 u2 CaptureTypeInference 纯函数（target membership 共源），仅展示用，最终类型以服务端 C2 识别为准"]
  - name: ShareResult
    kind: value-object
    description: 扩展侧两态结果（DESIGN v5 ExtensionPopup 语义：成功 ✓ 自动关；失败显示未运行态）
    attributes:
      - {name: captured, type: "case(outcome: CaptureOutcome)"}
      - {name: failed, type: "case(reason: ShareFailureReason)"}
  - name: ShareFailureReason
    kind: value-object
    description: 失败原因枚举（Q1=A 即时失败提示的唯一数据源）
    attributes:
      - {name: appNotRunning, type: "case", constraints: "目录缺失或连接拒绝（含上次运行残留的 stale 目录）"}
      - {name: channelUnreachable, type: "case", constraints: "已连接但响应超 5s（客户端断开按失败呈现）"}
      - {name: serverRejected, type: "case(status: Int)", constraints: "401 鉴权失败 / 400 载荷不合法 / 413 图片超限 / 500 服务端处理失败"}
      - {name: invalidItem, type: "case", constraints: "分享项类型不受支持或不可读——直接失败提示，不静默丢"}
relationships:
  - {from: ImageStore, to: ImageFileRef, cardinality: "1→*", via: store"}
  - {from: ImageStore, to: ImageResolution, cardinality: "1→1", via: "resolve/thumbnailFileURL"}
  - {from: ThumbnailGenerator, to: ImageStore, cardinality: "1→1", via: "store 内联"}
  - {from: CaptureServer, to: CaptureServerStartResult, cardinality: "1→1", via: start}
  - {from: CaptureServerStartResult, to: ChannelDirectory, cardinality: "1→0..1", via: "running 携带；degraded 不写目录"}
  - {from: CaptureMultipart, to: CaptureOutcome, cardinality: "1→1", via: "C2 submit（u2 CaptureService）"}
  - {from: ShareSubmission, to: ShareResult, cardinality: "1→1", via: "单次 POST"}
  - {from: ShareSubmission, to: ChannelDirectory, cardinality: "0..1→1", via: "每次现读（不缓存）"}
```

## 实体集摘要

十二实体三块：图片面（ImageFileRef/ImageResolution/ImageStore/ThumbnailGenerator——C3 实现，Q2=A 收录时同步缩略图；同一实现钉死符合 u2 ImageStoring 写面与 u4 ImageReading 只读面）；通道面（CaptureToken/ChannelDirectory/CaptureServer/CaptureServerStartResult/CaptureMultipart——C4 实现，token 启动期生成、目录 App Group 原子写、启动结果显式承载 degraded 终态）；扩展面（ShareSubmission/ShareResult/ShareFailureReason——进程外提交编排与 Q1=A 即时失败态）。业务零新增持久化——图片文件经 u3 自有库目录落盘，条目数据仍全经 C1；C2 语义（识别/判重/抓取/upsert）由服务端转接，u3 不复刻。
