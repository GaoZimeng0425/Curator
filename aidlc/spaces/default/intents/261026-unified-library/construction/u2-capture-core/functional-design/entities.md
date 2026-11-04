# 实体 — u2-capture-core

> 输入：[单元定义 unit-of-work](../../../inception/units-generation/unit-of-work.md)、[故事映射 story-map](../../../inception/units-generation/unit-of-work-story-map.md)、[需求 requirements](../../../inception/requirements-analysis/requirements.md)、[故事 stories](../../../inception/user-stories/stories.md)、[组件目录 components](../../../inception/domain-design/components.md)、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。U2 kind=library；网络仅 GET（NFR7 豁免面 = MetadataFetcher）。

## source-of-truth

```yaml
entities:
  - name: CapturePayload
    kind: port-input
    description: 调用方（U3 通道 / U4 面板）经契约 C2 提交的原始载荷
    attributes:
      - {name: source, type: enum, required: true, allowed: [url, imageData, name]}
      - {name: value, type: string, required: true, constraints: "url 时为 URL；name 时为名称"}
      - {name: imageBytes, type: binary, required: false}
      - {name: suggestedType, type: "enum[product, techStack, designImage, article, videoLink]", required: false}
      - {name: note, type: string, required: false}
      - {name: tags, type: "[string]", required: true, default: "[]"}
      - {name: comboItems, type: "[string]", required: false}
      - {name: purpose, type: string, required: false}
    constraints: ["source=imageData 时 imageBytes 必填（BR2.7）"]
  - name: CaptureOutcome
    kind: port-output
    description: 契约 C2 submit 的结果（本阶段 Q1=A 定稿）
    attributes:
      - {name: created, type: "case(LibraryItem, metadataDegraded: Bool)"}
      - {name: existing, type: "case(LibraryItem)"}
    constraints:
      - "与契约 C2 文本一致：created/existing 两 case；degradedMetadata 语义落在 created case 的 metadataDegraded 参数上（对契约摘要的同步说明，随 C2 owner 记录）"
      - "U1 预留的 item+isExisting 形状在 U2 落地时调整（u1 侧无其他消费方）"
  - name: FetchedMetadata
    kind: value-object
    description: 一次成功抓取的产物（Q3=B 范围）
    attributes:
      - {name: title, type: string, required: true}
      - {name: siteName, type: string, required: false, constraints: "持久化到 C1 LibraryItem.sourceSite"}
      - {name: faviconData, type: binary, required: false, constraints: "持久化经 C3 ImageStoring 挂点 → imageFileRef（U3 就绪前仅内存，见 BR2.5）"}
  - name: CaptureTypeInference
    kind: pure-function
    description: 类型识别（BR2.1），enum 命名空间 + static；零 IO 零状态
    attributes:
      - {name: infer, type: "(CapturePayload) -> ItemType"}
    constraints: ["启发式清单为设计决策：视频域名清单（youtube/bilibili/vimeo 等）→ videoLink；其余 url → article；imageData → designImage；name → techStack"]
  - name: MetadataFetcher
    kind: service
    description: URL 元数据抓取（Q2=A 同步窗口）
    attributes:
      - {name: fetch, type: "async (URL) throws -> FetchedMetadata", constraints: "恰两个原始 GET（HTML+favicon），各 2s 超时；只解析 og:title/og:site_name/favicon 声明"}
  - name: CaptureService
    kind: orchestrator
    description: 收录编排（BR2.6）与补抓（BR2.4）；依赖注入 C1 端口 + MetadataFetcher + 记录器协议
    attributes:
      - {name: submit, type: "(CapturePayload) async -> CaptureOutcome"}
      - {name: refetch, type: "async (canonicalKey) -> RefetchResult"}
  - name: CaptureDraft
    kind: internal-value
    description: 编排中间态（识别类型 + C1 LibraryItem 构造输入）
    attributes:
      - {name: type, type: ItemType, required: true}
      - {name: item, type: LibraryItem, required: true, constraints: "canonicalKey 推导复用 U1 URLNormalizer/BR1.2 合成语义"}
  - name: RefetchResult
    kind: value-object
    description: 补抓结果（BR2.4）
    attributes: [{name: updated, type: "case(LibraryItem)"}, {name: unchanged, type: "case(reason: String)"}]
relationships:
  - {from: CapturePayload, to: CaptureDraft, cardinality: "1→0..1", via: CaptureTypeInference}
  - {from: CaptureDraft, to: LibraryItem, cardinality: "1→1", via: "C1 find/upsert"}
  - {from: MetadataFetcher, to: FetchedMetadata, cardinality: "1→0..1"}
  - {from: FetchedMetadata, to: LibraryItem, cardinality: "1→0..1", via: "sourceSite/title 入库；favicon 经 C3 挂点"}
  - {from: CaptureService, to: CaptureOutcome, cardinality: "1→1"}
```

## 实体集摘要

七实体两层：端口层（CapturePayload/CaptureOutcome——契约 C2 形状，Q1=A 定稿）与服务层（CaptureTypeInference 纯函数、MetadataFetcher 全应用 U2 侧唯一出网点、CaptureService 编排器、CaptureDraft/RefetchResult 中间值）。持久化零新增——一切落库经 C1（`find`/`upsert`/`snapshot`/`mark` + 纯函数查询）；favicon 落盘经 C3 挂点（U3）。
