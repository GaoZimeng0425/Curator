# 业务规则 — u1-library-core

> 事实源 YAML + 人类可读摘要。规则编号 BRx.y 为追溯键。

## 事实源 YAML

```yaml
rules:
  - id: BR1.1
    statement: 条目唯一性由 canonicalKey 判定
    category: constraint
    applies_to: LibraryItem
    trigger: 任何条目写入（upsert）
    logic: IF 已存在同 canonicalKey 条目 THEN 返回 existing（不新建、不覆盖既有内容字段；tags 可并集合并） ELSE 创建
    violation: 无违规路径（判重是正常结果，调用方按 existing 分支处理）
    source: FR2.5
  - id: BR1.2
    statement: canonicalKey 推导沿用 URLNormalizer 归并语义
    category: policy
    applies_to: LibraryItem.canonicalKey
    trigger: key 计算
    logic: 有 URL 的条目 key = URL 规范化结果（v0.1 URLNormalizer 语义 + 跨源归并取 keys.min()）；无 URL 条目（如纯技术栈手录）用确定性合成 key（类型前缀 + title 规范化），保证同名重录判重
    violation: 任何 key 推导变更必须附存量状态兼容评估（project.md ALWAYS 规则）
    source: FR7.4, ADR-004
  - id: BR1.3
    statement: 类型必填字段约束
    category: validation
    applies_to: LibraryItem
    trigger: 条目写入
    logic: IF type=designImage THEN imageFileRef 必填；IF type∈{article,videoLink,product} THEN url 必填；IF type=techStack THEN title 必填（comboItems 可为空起步）
    violation: 拒绝写入并返回字段级错误（调用方保留输入，FR7.3 同型）
    source: FR1.3-FR1.6
  - id: BR1.4
    statement: 内容字段更新语义
    category: policy
    applies_to: LibraryItem
    trigger: 调用方对既有条目的更新请求（补抓补全/胶囊编辑/正文再收/标题修正）
    logic: IF 条目存在且请求携带内容字段 THEN 覆盖对应字段、未携带字段保留原值；tags 一律并集合并；canonicalKey/type/capturedAt/origin 不可变；更新后单条重算 searchText（BR3.1）
    violation: 请求变更不可变字段 → 拒绝该字段并返回错误（其余字段照常）
    source: FR2.4（补抓）, US2.3（胶囊编辑）, US2.2（批量打标签）
  - id: BR1.5
    statement: 标签跨五类统一命名空间
    category: policy
    applies_to: LibraryItem.tags / LibraryQuery
    trigger: 标签写入与筛选
    logic: 标签字符串在全部类型间同名同义（无类型前缀）；标签频次按全库统计，高频 top12 进侧栏数据
    violation: 无（规范行为）
    source: FR5.3
  - id: BR2.1
    statement: 状态挂载与条目库写路径解耦
    category: policy
    applies_to: UserMark
    trigger: 状态/收藏/笔记/已阅写入
    logic: UserMark 只按 canonicalKey 写入，永不引用条目对象；条目删除时 UserMark 保留；同 key 条目再出现即自动带出状态
    violation: 任何实现不得级联删除 UserMark
    source: ADR-001/ADR-004, 组件目录 UserStateStore 行为
  - id: BR2.2
    statement: 已阅语义保留（离箱语义移除）
    category: policy
    applies_to: UserMark.readAt
    trigger: 打开条目详情
    logic: 点开详情即写 readAt（幂等：已有值不重写）；收件箱队列/快照/自动跳转语义不存在（随模式移除）
    violation: 无
    source: FR6.4（保留部分）, v0.1 testViewMarksTriaged 的幂等断言语义迁移
  - id: BR3.1
    statement: searchText 逐条目预计算命中集
    category: calculation
    applies_to: LibrarySnapshot.entries[].searchText
    trigger: 条目创建或内容字段更新时（单条重算）
    logic: searchText = title + purpose + tags + url + body（文章正文入索引，Q1=A）的小写规范化拼接；搜索按子串命中
    violation: 无
    source: FR5.1, 契约 C1 开放问题（本设计闭合：正文入索引）
  - id: BR3.2
    statement: 查询纯函数性
    category: constraint
    applies_to: LibraryQuery
    trigger: 任意分区/搜索/筛选/排序调用
    logic: 查询只读 (items, marks, query) 输入产出数组，无 IO 无副作用无内部状态；store 不持查询结果
    violation: 实现不得在查询层缓存或写状态
    source: 组件目录 LibraryQuery, v0.1 既有约定
  - id: BR3.3
    statement: 分区/筛选/排序维度
    category: constraint
    applies_to: LibraryQuery
    trigger: 视图求值
    logic: 分区 = {all, recent7d, product, techStack, designImage, article, videoLink, favorite}；筛选维度 = type/tag/capturedAt 区间/status（含 nil=未定）；排序 ∈ {capturedAt 倒序（默认）, title 字典序}；多筛选条件取交集
    violation: 无结果时空态由调用方呈现（含「清除全部筛选」）
    source: FR4.1, FR5.2, US3.1-US3.3
```

## 规则摘要

| 规则 | 类别 | 一句话 | 来源 |
|---|---|---|---|
| BR1.1 | 约束 | 同 canonicalKey 判重，upsert 返回 created/existing | FR2.5 |
| BR1.2 | 策略 | key 推导沿用 URLNormalizer；变更需兼容评估 | FR7.4/ADR-004 |
| BR1.3 | 校验 | 类型必填字段（设计图=图、链接类=url、技术栈=title） | FR1.3-1.6 |
| BR1.4 | 策略 | 内容字段可更新（显式覆盖/tags 并集/标识不可变），更新即重算索引 | FR2.4/US2.2/US2.3 |
| BR1.5 | 策略 | 标签跨五类统一命名空间，频次全库统计 | FR5.3 |
| BR2.1 | 策略 | 状态按 key 弱挂载，永不随条目删除级联 | ADR-001/004 |
| BR2.2 | 策略 | 点开即已阅（幂等）；离箱语义已移除 | FR6.4 |
| BR3.1 | 计算 | searchText 逐条目预计算 = 名称+用途+标签+URL+正文（正文入索引） | FR5.1/Q1 |
| BR3.2 | 约束 | 查询纯函数、无 IO、store 不持结果 | 组件目录 |
| BR3.3 | 约束 | 分区/四维筛选/两种排序的成员判定 | FR4.1/FR5.2 |
