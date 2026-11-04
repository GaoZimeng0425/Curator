# 实体模型 — u1-library-core

> 输入：[单元定义](../../../inception/units-generation/unit-of-work.md) U1、[需求](../../../inception/requirements-analysis/requirements.md)（FR1.x 五类建模、FR2.5 判重、FR5.x 搜索）、[组件目录](../../../inception/domain-design/components.md)（ItemStore/UserStateStore/LibraryQuery）、[契约 C1](../../../inception/contract-design/contract-summary.md)。技术无关；完整 schema 以本文件 YAML 为唯一事实源。

## 事实源 YAML

```yaml
entities:
  - name: LibraryItem
    description: 五类内容的统一条目——资料库的唯一持久化主体
    attributes:
      - name: canonicalKey
        type: string
        required: true
        unique: true
        constraints: [URLNormalizer 规范 key 语义（ADR-004）；技术栈等无 URL 条目用确定性合成 key]
      - name: type
        type: enum
        required: true
        allowed: [product, techStack, designImage, article, videoLink]
      - name: title
        type: string
        required: true
        constraints: [非空；超长截断在展示层处理]
      - name: purpose
        type: string
        required: false
        constraints: [一句话用途（技术栈为主，其他类型可选）]
      - name: url
        type: string
        required: false
        constraints: [article/videoLink/product 必填；designImage/techStack 可空；归并 key 推导输入]
      - name: capturedAt
        type: datetime
        required: true
        default: 收录时刻
      - name: tags
        type: string-list
        required: false
        default: []
        constraints: [跨五类统一命名空间；去重保序]
      - name: sourceSite
        type: string
        required: false
        constraints: [元数据抓取所得站点名]
      - name: comboItems
        type: string-list
        required: false
        constraints: [仅 techStack；胶囊清单可增删排序]
      - name: body
        type: text
        required: false
        constraints: [仅 article；经扩展收录的正文]
      - name: imageFileRef
        type: string
        required: false
        constraints: [仅 designImage；ImageStore 不透明引用（契约 C3）]
      - name: origin
        type: enum
        required: true
        allowed: [manual, report, extension, share]
        default: manual
    entity_constraints:
      - designImage 必须有 imageFileRef；article/videoLink/product 必须有 url
      - origin=report 的条目只能由迁移器（u6）写入
    update_semantics:
      - 内容字段（title/purpose/sourceSite/comboItems/body/url/imageFileRef）可由调用方更新：显式传入才覆盖，未传入保留原值
      - tags 更新为并集合并（批量打标签不丢既有标签）；capturedAt/type/canonicalKey 不可变
      - origin 不可变（report 条目的内容字段同样可更新——补抓补全场景）
    relationships:
      - to: UserMark
        cardinality: 0..1
        direction: LibraryItem ← UserMark（按 canonicalKey 弱关联；条目删除状态保留）
  - name: UserMark
    description: 用户主观状态覆盖层——语义沿用 v0.1（挂规范 key，与条目库写路径解耦）
    attributes:
      - name: canonicalKey
        type: string
        required: true
        unique: true
      - name: status
        type: enum
        required: false
        allowed: [wantToTry 想试, installed 已装, inUse 在用, dropped 放弃]
        constraints: [nil = 未定；triageOrder 决定排序权重（v0.1 语义）]
      - name: favorite
        type: boolean
        required: true
        default: false
      - name: note
        type: text
        required: false
      - name: readAt
        type: datetime
        required: false
        constraints: [点开详情即写入（已阅语义保留）；收件箱离箱语义随模式移除]
    relationships:
      - to: LibraryItem
        cardinality: 0..1
        direction: UserMark → LibraryItem（canonicalKey 弱关联；目标可暂不存在）
  - name: LibrarySnapshot
    description: 查询层输入的内存投影（非持久化实体）——逐条目的派生 searchText + 状态映射
    attributes:
      - name: entries
        type: list of (LibraryItem, searchText)
        required: true
        constraints: [searchText 为逐条目派生值：title + purpose + tags + url + body（Q1=A 正文入索引）小写规范化拼接；条目写入/更新时单条重算（BR3.1）]
      - name: marks
        type: map<canonicalKey, UserMark>
        required: true
        constraints: [键集独立于条目集（弱挂载语义）；查询按 key 关联不按对象引用]
```

## 实体集摘要

两个持久化实体（LibraryItem 五类统一、UserMark 状态覆盖）共享一个容器（ADR-001）；LibraryItem 携带显式更新语义（内容字段可更新、tags 并集、标识不可变）。一个内存投影（LibrarySnapshot：逐条目派生 searchText + 状态映射）承载查询与搜索。条目与状态按 canonicalKey 弱关联——保留「条目消失状态保留、同 key 再收录即复活」的既有语义。
