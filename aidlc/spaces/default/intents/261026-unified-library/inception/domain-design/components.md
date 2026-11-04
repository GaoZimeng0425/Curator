# 组件目录 — Curator 统一资料库

> 输入：[需求](../requirements-analysis/requirements.md)、[用户故事](../user-stories/stories.md)、CodeKB [architecture](../../../codekb/Curator/architecture.md)/[component-inventory](../../../codekb/Curator/component-inventory.md)、[团队实践](../practices-discovery/team-practices.md)、领域设计问答 Q1-Q2（单一 SwiftData 库 / 本地 HTTP 通道）。组件 = 我们写的代码；SwiftData/URLSession/文件系统是外部依赖。

## Part A — 机器可读目录

```yaml
components:
  - name: ItemStore
    summary: 五类条目的唯一持久化归宿（单一 SwiftData 库），判重与归并 key 沿用
    behaviour: >
      持有 LibraryItem 实体族（产品/技术栈/设计图/文章/视频共用一实体+类型字段）；
      canonicalKey = URLNormalizer 语义沿用的规范 key（project.md ALWAYS 规则），
      同 key 判重；写入原子（SwiftData save）；为查询层提供全量条目快照（@Observable）。
    responsibilities:
      - LibraryItem 实体的增改查（收录写入/编辑/删除）
      - canonicalKey 判重（重复收录返回既有条目）
      - 条目快照发布（供 LibraryQuery/视图）
    depends_on: []
    dependents:
      - component: CaptureService
        interaction: 判重检查与收录落库
      - component: MigrationRunner
        interaction: 迁移写入既有收藏
      - component: Presentation
        interaction: 浏览/详情/编辑读写
    external_dependencies:
      - name: SwiftData ModelContainer（与 UserStateStore 共享同一容器）
        kind: database
        purpose: 五类条目 + 用户状态单一持久化容器（ADR-001）
    entities:
      - name: LibraryItem
        identifier: canonicalKey
        attributes: [type, title, url, capturedAt, tags, sourceSite, comboItems, body, imageFileRef, origin]
  - name: UserStateStore
    summary: 用户主观状态（状态/收藏/笔记/已阅）——v0.1 语义原样保留
    behaviour: >
      UserMark 按规范 key 挂载（ALWAYS 规则）；写路径与条目库解耦（条目消失状态保留、同 key 复活）；
      inMemory 注入口供测试。
    responsibilities:
      - UserMark 读写（状态/收藏/笔记/已阅）
      - SwiftData 持久化（autosave 关、变更即 save）
    depends_on: []
    dependents:
      - component: Presentation
        interaction: 状态/收藏/笔记交互
      - component: MigrationRunner
        interaction: 迁移写入既有状态
    external_dependencies:
      - name: SwiftData ModelContainer（与 ItemStore 共享同一容器）
        kind: database
        purpose: 同 ADR-001
    entities:
      - name: UserMark
        identifier: canonicalKey
        attributes: [status, favorite, note, readAt]
        references:
          - entity: LibraryItem
            owned_by: ItemStore
            relationship: 每个 UserMark 通过 canonicalKey 对应一个（可能暂不存在的）条目
  - name: CaptureService
    summary: 收录编排——类型识别、判重、元数据/图片编排、落库
    behaviour: >
      输入 CapturePayload（URL/图片数据/名称 + 可选 note/tags）；按 URL 规则识别类型（视频站→视频、
      文章特征→文章、图片 URL→设计图、其余 URL→文章、纯文本→需显式类型）；判重命中返回既有条目
      （不新增）；元数据抓取失败降级裸链接收录（不阻塞）；技术栈类型含组合清单与用途字段。
    responsibilities:
      - 收录编排（面板/拖拽/分享/扩展四入口共用）
      - URL→类型识别规则
      - 判重决策
    depends_on:
      - component: ItemStore
        interaction: 判重查询与条目写入
        style: sync
      - component: MetadataFetcher
        interaction: URL 元数据抓取（允许失败降级）
        style: sync
      - component: ImageStore
        interaction: 图片文件落盘取引用
        style: sync
    dependents:
      - component: CaptureServer
        interaction: 扩展/分享菜单提交的收录执行
      - component: Presentation
        interaction: 收录面板/拖拽提交
    external_dependencies: []
    entities: []
  - name: MetadataFetcher
    summary: 联网元数据抓取（标题/站点名），失败即降级
    behaviour: >
      URLSession 抓取 URL 的 title/og 元数据；超时与错误一律返回 nil（调用方降级裸链接）；
      只读 GET，不跟随登录态；补抓入口供降级条目事后补全。
    responsibilities:
      - URL→元数据抓取与补抓
    depends_on: []
    dependents:
      - component: CaptureService
        interaction: 收录时的元数据增强
    external_dependencies:
      - name: URLSession
        kind: other
        purpose: HTTP GET 抓取页面元数据（NFR7 白名单内）
    entities: []
  - name: ImageStore
    summary: 图片文件库目录管理——复制入库、原子写、引用解析
    behaviour: >
      收录图片复制进库目录（不引用原位置）；写法为临时文件+rename 原子落盘（NFR4）；
      生成缩略图缓存；文件缺失时返回占位标记（不抛错阻断）。
    responsibilities:
      - 库目录布局与命名
      - 图片复制/原子写/缩略图
      - imageFileRef ↔ 磁盘路径解析
    depends_on: []
    dependents:
      - component: CaptureService
        interaction: 图片收录落盘
      - component: Presentation
        interaction: 设计图缩略图/大图加载
    external_dependencies:
      - name: FileManager（库目录 ~/Library/Application Support/Curator/Library，实现期可调）
        kind: object-store
        purpose: 图片文件与缩略图存放
    entities: []
  - name: CaptureServer
    summary: 本地 HTTP 收录通道（127.0.0.1 随机端口 + token 鉴权）
    behaviour: >
      主应用运行时监听回环地址随机端口；请求须带启动期生成的一次性 token（扩展配置时注入）；
      POST /capture 接收 CapturePayload JSON（含可选正文/图片 base64）；主应用未运行时端口不存在，
      扩展侧呈现失败态（不排队）。分享菜单目标在应用未运行时先拉起主应用再提交。
    responsibilities:
      - 本地收录端点与鉴权
      - 扩展/分享菜单与 CaptureService 之间的转接
    depends_on:
      - component: CaptureService
        interaction: 提交收录
        style: sync
    dependents:
      - component: BrowserExtension
        interaction: 扩展提交当前页/图片/链接/正文
      - component: ShareExtension
        interaction: 分享菜单提交
    external_dependencies:
      - name: 本地 HTTP 监听（Foundation/Network）
        kind: other
        purpose: 回环端口服务（ADR-002）
    entities: []
  - name: BrowserExtension
    summary: Chromium 扩展（wxt，Chrome/Edge 一套 Manifest V3）
    behaviour: >
      极简 popup（M5）：识别当前页类型 + 一键 Capture；文章页抓正文（复用 memory-prosthetic 的
      wxt 方案）；不可达 CaptureServer 时显示失败态与重试（不排队不静默丢）。
    responsibilities:
      - popup UI 与页面信息/正文/图片采集
      - 与 CaptureServer 的提交协议
    depends_on:
      - component: CaptureServer
        interaction: fetch 提交 CapturePayload
        style: sync
    dependents: []
    external_dependencies:
      - name: Chrome/Edge Extension API（Manifest V3）
        kind: third-party-api
        purpose: 浏览器集成
    entities: []
  - name: ShareExtension
    summary: 系统分享菜单目标（Share Extension target）
    behaviour: >
      接收 URL/文本/图片分享；主应用运行时直接提交 CaptureServer；未运行时拉起主应用后提交；
      成功/失败以系统通知反馈。
    responsibilities:
      - 分享载荷 → CapturePayload 转换与提交
    depends_on:
      - component: CaptureServer
        interaction: 提交收录（必要时先拉起主应用）
        style: sync
    dependents: []
    external_dependencies:
      - name: AppKit Share Extension 框架
        kind: other
        purpose: 系统分享集成
    entities: []
  - name: MigrationRunner
    summary: 一次性迁移——报告 md + 旧状态 → 新库，附校验
    behaviour: >
      首启检测旧数据：用既有 DailyReportParser（内部保留）解析三本手册 → 连同旧 UserStateStore
      状态按 canonicalKey 写入新库；幂等可重试；校验数量与状态分布 100% 比对，差异出清单；
      原始 md 永不写/删；迁移完成后报告通道（DirectoryWatcher 挂载/设置项）整体退役。
    responsibilities:
      - 旧数据读取与转换
      - 迁移写入与幂等重试
      - 校验报告（差异清单）
      - 报告通道退役（移除监听与设置入口）
    depends_on:
      - component: ItemStore
        interaction: 条目写入
        style: sync
      - component: UserStateStore
        interaction: 状态写入
        style: sync
    dependents: []
    external_dependencies:
      - name: 既有 DailyReportParser（v0.1 代码，迁移专用保留）
        kind: other
        purpose: md → ProjectEntry 解析（迁移后仅存于此组件用途）
    entities:
      - name: MigrationReport
        identifier: runId
        attributes: [itemCount, markCount, diffs, verified]
  - name: LibraryQuery
    summary: 纯函数查询层——五类分区/搜索/筛选/排序（v0.1 模式扩展）
    behaviour: >
      输入 [LibraryItem] + UserMark 快照；分区（五类/全部/最近）、搜索（预计算 searchText）、
      筛选（类型/标签/时间/状态）、排序；无状态无 IO，全部可单测。
    responsibilities:
      - 所有列表/网格的成员判定与排序逻辑
    depends_on: []
    dependents:
      - component: Presentation
        interaction: 视图求值
    external_dependencies: []
    entities: []
  - name: Presentation
    summary: SwiftUI 视图层——分区画廊/瀑布流/详情/收录面板（DESIGN.md v5）
    behaviour: >
      五类分区侧栏、设计图瀑布流（多选/大图浮层）、技术栈组合详情、收录面板（技术栈展开变体）、
      迁移首启卡、搜索结果统一网格；收件箱视图/命令随 FR6.4 移除；键盘与 VoiceOver 按
      accessibility-checklist。
    responsibilities:
      - 全部界面结构与交互（含三收录入口的 UI 侧）
    depends_on:
      - component: ItemStore
        interaction: 条目读取
        style: sync
      - component: UserStateStore
        interaction: 状态/收藏/笔记读写
        style: sync
      - component: LibraryQuery
        interaction: 列表求值
        style: sync
      - component: CaptureService
        interaction: 面板/拖拽收录提交
        style: sync
      - component: ImageStore
        interaction: 图片加载
        style: sync
    dependents: []
    external_dependencies:
      - name: SwiftUI/AppKit
        kind: other
        purpose: UI 框架
    entities: []
```

## Part B — 人类可读视图

### Component Diagram

```mermaid
flowchart LR
    BE[BrowserExtension] --> CSrv[CaptureServer]
    SE[ShareExtension] --> CSrv
    CSrv --> CS[CaptureService]
    UI[Presentation] --> CS
    CS --> IS[ItemStore]
    CS --> MF[MetadataFetcher]
    CS --> ImgS[ImageStore]
    MR[MigrationRunner] --> IS
    MR --> US[UserStateStore]
    UI --> IS
    UI --> US
    UI --> LQ[LibraryQuery]
    UI --> ImgS
```

<!-- 文字版：BrowserExtension/ShareExtension → CaptureServer → CaptureService →（ItemStore/MetadataFetcher/ImageStore）；Presentation → CaptureService/ItemStore/UserStateStore/LibraryQuery/ImageStore；MigrationRunner → ItemStore+UserStateStore。无环。 -->

### Component Summary

| Component | Purpose | Depends On | Dependents | Entities Owned |
|---|---|---|---|---|
| ItemStore | 五类条目唯一持久化 + 判重 | — | CaptureService/MigrationRunner/Presentation | LibraryItem |
| UserStateStore | 用户状态（v0.1 语义保留） | — | Presentation/MigrationRunner | UserMark |
| CaptureService | 收录编排/类型识别/判重 | ItemStore/MetadataFetcher/ImageStore | CaptureServer/Presentation | — |
| MetadataFetcher | 联网元数据（降级友好） | — | CaptureService | — |
| ImageStore | 图片库目录/原子写/缩略图 | — | CaptureService/Presentation | — |
| CaptureServer | 本地 HTTP 通道 + token | CaptureService | BrowserExtension/ShareExtension | — |
| BrowserExtension | wxt 扩展（popup+正文抓取） | CaptureServer | — | — |
| ShareExtension | 系统分享目标 | CaptureServer | — | — |
| MigrationRunner | 一次性迁移+校验+通道退役 | ItemStore/UserStateStore | — | MigrationReport |
| LibraryQuery | 纯函数查询层 | — | Presentation | — |
| Presentation | 全部 UI（v5） | 五个（见目录） | — | — |

### Entity Ownership

| Entity | Owning Component | Identifier | Attributes | References |
|---|---|---|---|---|
| LibraryItem | ItemStore | canonicalKey | type/title/url/capturedAt/tags/sourceSite/comboItems/body/imageFileRef/origin | — |
| UserMark | UserStateStore | canonicalKey | status/favorite/note/readAt | LibraryItem（ItemStore，按 key 关联） |
| MigrationReport | MigrationRunner | runId | itemCount/markCount/diffs/verified | — |

### External Dependencies

| Component | Dependency | Kind | Purpose |
|---|---|---|---|
| ItemStore / UserStateStore | SwiftData ModelContainer（共享） | database | 单一持久化容器（ADR-001） |
| MetadataFetcher | URLSession | other | 元数据 GET（NFR7 白名单） |
| ImageStore | FileManager（库目录） | object-store | 图片与缩略图 |
| CaptureServer | 本地 HTTP 监听 | other | 回环端口服务（ADR-002） |
| BrowserExtension | Chrome/Edge Extension API | third-party-api | 浏览器集成 |
| ShareExtension | AppKit Share Extension | other | 分享集成 |
| MigrationRunner | 既有 DailyReportParser | other | 迁移专用解析 |
| Presentation | SwiftUI/AppKit | other | UI 框架 |

### Rationale（含 Alternatives Rejected）

| Component | 为何是独立构建块 | Alternatives Rejected |
|---|---|---|
| ItemStore | 数据所有权核心：唯一写路径 + 判重语义，所有入口汇聚于此 | 双库并行（事实/状态分容器——Q1 弃）；JSON 文件库（Q1 弃） |
| UserStateStore | 变化率与写路径独立于条目（浏览即写已阅）；v0.1 契约测试在位 | 并入 ItemStore 单组件（状态写频远高于条目，混装放大耦合） |
| CaptureService | 四入口共用的编排点；类型规则/判重只此一份 | 各入口各自落库（规则四份、判重不一致） |
| MetadataFetcher | 唯一网络边界，失败降级语义集中；NFR7 白名单可审计 | 内联进 CaptureService（网络细节渗入编排逻辑） |
| ImageStore | 唯一文件系统写边界（原子写纪律集中） | 同上 |
| CaptureServer | 进程间边界独立生命周期（随主应用起停），鉴权隔离 | Native Messaging / URL scheme（ADR-002 弃） |
| BrowserExtension / ShareExtension | 独立构建产物（扩展 target / share target），交付与装载机制不同 | 并入主应用 target（不可能：系统要求独立 target） |
| MigrationRunner | 一次性生命周期（跑完即退役路径明确），校验逻辑独立可测 | 迁移逻辑散进各 store（退役时拆不干净） |
| LibraryQuery | 纯函数无 IO，全部列表逻辑可脱 UI 测试（v0.1 既有模式沿用） | 查询下沉 store（store 持过滤结果，违背现行约定） |
| Presentation | 唯一 UI 边界；DESIGN.md v5 的全部落地 | — |
