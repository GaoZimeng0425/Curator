# 功能规格 — u2-capture-core

> 输入：[实体 entities](entities.md)（YAML 为数据形状事实源）、[规则 rules](rules.md)（YAML 为决策事实源）、[契约 contract-summary](../../../inception/contract-design/contract-summary.md)。本文件是**工作流与状态机的事实源**，承载 US1.1/US1.2/US1.3/US1.4/US1.6 的编排侧行为。

## W1. submit(payload) 收录编排（US1.1 / US1.3 / US1.4 / US1.6）

```
调用方（U4 面板 / U3 通道，经 C2）→ CaptureService.submit(payload)
  1. CaptureTypeInference.infer(payload) → 预填类型（面板可改，最终类型以提交为准）（BR2.1）
  2. canonicalKey 推导：url 类按 URLNormalizer 语义、name 类按 U1 BR1.2 合成语义（U1 侧完成，本单元传值）
  3. 判重（只读）：C1 ItemStoring.find(canonicalKey)（BR2.2）
       命中 → return .existing(既有条目)（全程零网络；url 类调用方按 FR2.5 跳转选中）
  4. source=url 未命中：MetadataFetcher.fetch(url)（同步 ≤2s，BR2.3/BR2.5）
       成功 → title/sourceSite(/favicon→C3 挂点) 补入 draft
       失败/超时 → 裸链接 draft（title=host，metadataDegraded=true）
  5. source=name（US1.6）：comboItems/purpose 入 draft（跳过抓取，已走第 3 步判重）
  6. source=imageData（US1.4）：designImage draft → C3 ImageStoring 挂点（BR2.7）
       挂点报错 → 上抛，无条目产生
  7. C1 ItemStoring.upsert(item) —— 每次 submit 恰一次（BR2.6）
       → .created(item, metadataDegraded:)（新收录立即进对应分区可见，FR2.7）
```

- U1 端口异常（容器错误）：上抛调用方 + 记录器协议留痕（U1 PulseLog 模式），不吞错、不半写。
- MainActor 编排；fetch 为 async 挂起（2s 上限）；面板在等待期显示进行中状态（Enter 后 ≤2s 完成体感，AC1.1.3/NFR2）。

### W1 状态机（单次 submit）

```mermaid
stateDiagram-v2
    [*] --> Inferring: submit
    Inferring --> DedupChecking: 类型+key 就绪
    DedupChecking --> ExistingReturned: find 命中（终态，零网络）
    DedupChecking --> Fetching: url 未命中
    DedupChecking --> Storing: name/imageData 来源（跳过抓取）
    Fetching --> Storing: 成功（带元数据）
    Fetching --> Storing: 超时/失败（降级裸链接）
    Storing --> CreatedReturned: upsert 恰一次成功（终态）
    Storing --> Failed: C1 端口/C3 挂点异常（终态，上抛+留痕）
```

## W2. refetch(canonicalKey) 手动补抓（US1.2 / AC1.2.3）

- 触发：用户对（裸）链接条目触发补抓。
- 流程：`C1 snapshot/find` 取既有条目 → `MetadataFetcher.fetch(url)`（BR2.5 同边界）→ 成功：构造补全 LibraryItem → `C1 upsert`（U1 BR1.1/BR1.4 归并：tags 并集、不可变字段不动）→ `.updated(item)`；失败：条目不变 → `.unchanged(reason)` 界面提示。
- 单次操作无长状态机；upsert 原子性保证无半写。

## W3. 类型识别（US1.1 / AC1.1.2）

- `CaptureTypeInference.infer` 纯函数：BR2.1 优先级；契约用例直测（视频域名清单、普通 URL、imageData、name、suggestedType 覆盖各路径）。

## 错误与降级矩阵

| 失败点 | 行为 | 用户可见 |
|---|---|---|
| fetch 超时/网络断/站点拒绝（W1） | 降级裸链接入库（metadataDegraded=true） | 条目内联提示「元数据稍后可补抓」（AC1.2.2） |
| refetch 失败（W2） | 条目不变 | 提示本次补抓失败 |
| C1 端口异常（W1/W2） | 上抛，无条目/无变更 | 调用方（面板/通道）报错 |
| C3 挂点报错（W1 第 6 步） | 上抛，无条目 | 面板报错说明原因（AC1.4.3） |

## 派生视图

### 实体关系（派生自 entities.md YAML）

```mermaid
erDiagram
    CapturePayload ||--o CaptureDraft : "CaptureTypeInference"
    CaptureDraft ||--o| LibraryItem : "C1 find/upsert"
    MetadataFetcher ||--o| FetchedMetadata : "fetch (<=2s, HTML+favicon)"
    FetchedMetadata ||--o| LibraryItem : "title/sourceSite; favicon 经 C3"
    CaptureService ||--o CaptureOutcome : "submit"
    CaptureService ||--o RefetchResult : "refetch"
```

### 规则摘要（派生自 rules.md YAML）

| 规则 | W 流程落点 |
|---|---|
| BR2.1 类型识别 | W1 步骤 1 / W3 |
| BR2.2 find 判重 | W1 步骤 3 |
| BR2.3 同步抓取窗口 | W1 步骤 4 |
| BR2.4 补抓 | W2 |
| BR2.5 网络边界/favicon 路径 | W1 步骤 4 / W2 |
| BR2.6 编排顺序（upsert 恰一次） | W1 步骤 3-7 |
| BR2.7 图片挂点 | W1 步骤 6 |
