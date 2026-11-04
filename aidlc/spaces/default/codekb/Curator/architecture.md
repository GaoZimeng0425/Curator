# Architecture — Curator

## Architecture Analysis

### System Overview

单进程 macOS SwiftUI 桌面应用,三层单向数据流:

- **解析/领域层(纯函数)**:`DailyReportParser`(md → `ProjectEntry`)、`URLNormalizer`(URL → 规范 key)、`LibraryBuilder`(entries → `Project`)、`LibraryQuery`(分区/搜索/排序)——全部无状态、无 IO、可单测
- **存储层**:`LibraryStore`(@Observable,三本手册的只读内存镜像,全量重扫)、`UserStateStore`(@Observable + SwiftData,用户主观状态)、`DirectoryWatcher`(VFS 监听)
- **UI 层**:`CuratorApp`(组合根,environment 注入三个 store/model)→ `MainSplitView` → 侧栏/画廊/收件箱列表/详情浮层

md 文件(事实来源)与 SwiftData(用户状态)两条数据通道在视图层汇合:视图同时读 `LibraryStore.projects` 与 `UserStateStore` 渲染。

### Architectural Style

单体(Monolithic)桌面应用,特征为:

- 单 target `Curator` + 测试 target,无子模块/包划分
- MVVM 变体:@Observable store(状态)+ 纯函数查询层 + 声明式视图;无 Combine/回调绑定
- 「只读镜像 + 全量重扫」而非增量同步(`LibraryStore.scan()` 注释明示此为有意取舍:毫秒级、免增量复杂度)

### Component Relationships

```mermaid
flowchart LR
    MD["三本手册日报 md(事实来源)"] --> WS["DirectoryWatcher ×3(VFS)"]
    WS -->|防抖 600ms| LS["LibraryStore(只读镜像)"]
    LS --> PR["DailyReportParser"] --> EN["ProjectEntry"]
    EN --> LB["LibraryBuilder(+URLNormalizer key)"] --> PJ["Project"]
    PJ --> LS
    SD[("SwiftData: ProjectState")] --> US["UserStateStore"]
    subgraph UI["SwiftUI 视图层"]
        CA["CuratorApp(组合根)"] --> MS["MainSplitView"]
        MS --> SB["SidebarView"] & GV["GalleryView"] & PLV["ProjectListView"] & PD["ProjectDetailView"] & SV["SettingsView"]
    end
    CA -->|environment| LS & US & AM["AppModel"]
    LS & US --> UI
    AM -->|selectedKey/section| UI
    UI -->|写| US
```

文字版:md 文件 → DirectoryWatcher(变化时)→ LibraryStore.scan → DailyReportParser → ProjectEntry → LibraryBuilder(用 URLNormalizer 归一 key)→ Project 数组回到 LibraryStore;CuratorApp 把 LibraryStore / UserStateStore / AppModel 注入 environment,视图层读三者渲染,写操作只落在 UserStateStore。

### Data Flow

1. 启动:首帧后延迟 150ms(规避 AppKit NSTableView 重入断言)→ `scan()` + `startWatching()`
2. 变更:任一手册目录写入事件 → 600ms 防抖 → 全量重扫 → `@Observable` 推动全 UI 刷新
3. 读路径:视图每次求值调 `LibraryQuery.projects(section/search/tag/sort)` 纯函数过滤;`Project.searchText` 在构建时一次性预计算(搜索是每按键路径)
4. 写路径:只有 `UserStateStore`(状态/收藏/笔记/已阅)→ SwiftData;`Project.key` = 所有归并 key 的字典序最小值,保证状态挂载与扫描顺序无关

### Key Design Decisions

- **两条独立数据通道**:md 重扫永不触碰用户状态;项目消失后状态保留,同 URL 再收录即"复活"
- **收件箱"邮件契约"**:选中即已阅(`AppModel.view` → `markTriaged`),状态标记是可选第二步;收件箱浏览期成员 = 进入时快照(已读行不消失,防点击行跳变,回归测试钉死)
- **纯函数查询层**:分区/搜索/排序集中在 `LibraryQuery`,store 只存原始数组——所有列表逻辑可脱离 UI 单测
- **跨源归并 key**:主链接 key + GitHub 别名 key(PH 条目的 `githubURL` 也参与),`keys.min()` 作规范 id
- **解析容错优先**:两遍式解析 + 详情段字段覆盖表格 + 旧格式回填(「仓库」字段取 URL),fixtures 锁住三源格式行为

### Improvement Opportunities

- `scan()` 移出主线程(当前同步全量解析,规模增长后卡顿)
- GalleryView 每次 render 重复计算 `projects` 两次(body 内未缓存)
- 卡片/行的 `scoreView` 重复实现可上提共享
- `try? context.save()` 静默吞错,应至少记日志
- 无 CI/lint/覆盖率,质量门禁完全依赖本地

## Interaction Diagrams

### 1. 启动扫描(报告文件 → 解析 → 资料库)

```mermaid
sequenceDiagram
    participant App as CuratorApp.task
    participant LS as LibraryStore
    participant P as DailyReportParser
    participant B as LibraryBuilder
    App->>LS: 延迟 150ms 后 scan()
    loop 每个 Source(三本手册)
        LS->>LS: 列目录,筛选 \d{4}-\d{2}-\d{2}.md
        LS->>P: parse(markdown, fileName, source)
        P-->>LS: [ProjectEntry](表格遍+详情段遍,BuilderIndex 同 URL 合并)
    end
    LS->>B: buildProjects(entries)
    B-->>LS: [Project](主链接 key + GitHub 别名 key 归并)
    LS->>LS: 发布 projects/@Observable 刷新 UI
    App->>LS: startWatching()(3× DirectoryWatcher)
```

文字版:启动后延迟 150ms 调 `LibraryStore.scan()`,依次读三本手册目录下匹配日期命名的 md,每个文件交给 `DailyReportParser.parse`(第一遍速览表、第二遍详情段,同 URL 在 `BuilderIndex` 内合并),全部条目交 `LibraryBuilder.buildProjects` 归并成 `Project` 数组发布;随后 `startWatching()` 挂三个 `DirectoryWatcher`。

### 2. 画廊浏览与用户状态叠加(资料库 → 画廊 → overlay)

```mermaid
sequenceDiagram
    participant U as 用户
    participant GV as GalleryView
    participant Q as LibraryQuery
    participant LS as LibraryStore
    participant US as UserStateStore
    participant PD as ProjectDetailView
    U->>GV: 点击卡片
    GV->>US: model.view(key, states)
    US->>US: markTriaged(key)→SwiftData 保存
    GV->>PD: 抽屉浮层展示(480pt 右缘)
    PD->>LS: project(selectedKey)
    PD->>US: status/favorite/note 读取渲染
    U->>PD: 改状态(分段控件)/ 收藏 / 笔记
    PD->>US: setStatus / toggleFavorite / setNote(500ms 防抖)
    US-->>GV: @Observable 变更,卡片圆点/星标即时更新
```

文字版:视图同时读 `LibraryStore`(项目事实)与 `UserStateStore`(主观状态)渲染;用户在画廊点卡片 → `AppModel.view` 选中并标记已阅 → 右缘抽屉 `ProjectDetailView` 打开;状态/收藏/笔记写入 `UserStateStore`(SwiftData 持久化),`@Observable` 立即回推卡片圆点、星标与列表过滤结果。

### 3. 收件箱审阅(⌘1-3 打标 → 自动跳下一条)

```mermaid
sequenceDiagram
    participant U as 用户
    participant PLV as ProjectListView(收件箱)
    participant AM as AppModel
    participant US as UserStateStore
    participant Q as LibraryQuery
    Note over PLV: 进入收件箱时对未阅成员做快照(inboxSnapshot)
    U->>PLV: 选中行(点开即已阅,行留在快照里)
    U->>AM: ⌘1/⌘2/⌘3
    AM->>US: setStatus(想试/已装/放弃, for key)
    AM->>Q: projects(section: .inbox, ...)取剩余
    AM-->>PLV: selectedKey = 剩余第一条(自动跳下一条)
```

文字版:进入收件箱时 `ProjectListView` 对当时的未阅成员做快照(`LibraryQuery.projects(.inbox).map(\.key)`);浏览期选中行即经 `AppModel.view` 标记已阅但行不消失;按 ⌘1-3 触发 `AppModel.triage` → `UserStateStore.setStatus` 写库,再重查收件箱剩余项,把选中移到下一条;离开再进入才重算成员。
