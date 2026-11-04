# Code Structure — Curator

## 包/模块组织

单一 XcodeGen 工程,一个 app target + 一个测试 target;模块边界靠目录与访问级别(无 Swift Package 拆分):

```
Curator/
├── App/                 # 组合根 + UI 状态 + 查询层
│   ├── CuratorApp.swift     # @main、场景/命令菜单/启动自检
│   └── AppModel.swift       # AppModel、LibrarySection、ProjectSortOrder、TriageIntent、LibraryQuery
├── Models/              # 纯领域层(全部值类型/无 IO)
│   ├── ProjectEntry.swift      # 单次收录记录 + 文件名日期解析
│   ├── Project.swift           # 归并后的项目 + LibraryBuilder
│   ├── ProjectStatus.swift     # 四态生命周期枚举
│   ├── Source.swift            # 三来源枚举(含目录名映射)
│   └── URLNormalizer.swift     # URL → 归并 key
├── Parsing/
│   └── DailyReportParser.swift # 两遍式 md 解析 + BuilderIndex/EntryBuilder(405 行,最大文件)
├── Stores/              # 有状态层
│   ├── LibraryStore.swift      # @Observable 只读镜像 + 全量重扫
│   ├── UserStateStore.swift    # @Observable + SwiftData(ProjectState @Model 同文件)
│   └── DirectoryWatcher.swift  # DispatchSource VFS 监听
├── Theme/
│   └── Design.swift        # 设计令牌(DESIGN.md 的代码侧)+ Color.dynamic/NSColor(hex:)
└── Views/               # 全部 SwiftUI 视图
    ├── MainSplitView.swift / SidebarView.swift / GalleryView.swift
    ├── ProjectListView.swift(含 ProjectContextMenu)/ ProjectDetailView.swift
    ├── ProjectCard.swift / ProjectRow.swift / Components.swift / SettingsView.swift
└── Info.plist            # 由 project.yml 属性注入
CuratorTests/
├── CuratorTests.swift    # 20 个 XCTest 用例(5 个套件)
└── Fixtures/             # 5 个日报样例 md(打包为 bundle 资源)
```

## 文件分类(Source File Classification)

| 分类 | 文件 |
|---|---|
| Model/Entity | ProjectEntry.swift、Project.swift、ProjectStatus.swift、Source.swift、URLNormalizer.swift、UserStateStore.swift 内的 `ProjectState`(@Model) |
| Service/UseCase | DailyReportParser.swift、Project.swift 内 `LibraryBuilder`、AppModel.swift 内 `LibraryQuery` |
| Controller/状态 | AppModel.swift、LibraryStore.swift、UserStateStore.swift |
| Utility/Helper | DirectoryWatcher.swift、Design.swift、Components.swift(共享组件与 LinkOpener/SystemSettings) |
| Configuration | project.yml、Info.plist、project.pbxproj(生成物)、Curator.xcscheme(生成物) |
| Test | CuratorTests.swift + Fixtures/*.md |
| Static/Asset | 无(设计规范以 DESIGN.md 文档形式存在,非资产) |

## 代码模式(Code Patterns)

- **无状态枚举命名空间**:`DailyReportParser`、`LibraryQuery`、`URLNormalizer`、`LibraryBuilder`、`LinkOpener` 均为 `enum` + static 函数(Swift 无例单惯用法)
- **@Observable + environment 注入**:三个可观察对象(LibraryStore/UserStateStore/AppModel)在 `CuratorApp` 用 `@State` 持有、`.environment()` 下发;视图统一 `@Environment(X.self)` 读取
- **纯函数查询层**:`LibraryQuery` 接收 `[Project] + UserStateStore` 作参数,store 不持有过滤结果
- **Builder 收集**:`BuilderIndex`/`EntryBuilder` 在单文件内按规范 key 合并同 URL 条目、保持首现顺序
- **防抖 Task**:重扫防抖 600ms(`LibraryStore.scheduleRescan`)、笔记保存防抖 500ms(`ProjectDetailView.scheduleNoteSave`),均为 `Task.sleep` + cancel 模式
- **回归注释文化**:多处"为什么"注释钉住隐性契约(收件箱快照、启动延迟 150ms、badge 吞点击、定价字段不覆盖)
- **中文 UI 字符串直写代码**,无 LocalizedString 表

## 依赖方向(内部)

Models ← Parsing(Parser 产出 ProjectEntry)← Stores(LibraryStore 编排)← App(AppModel/LibraryQuery 消费)← Views;UserStateStore 只被 UI 层与 AppModel/LibraryQuery 读写;`Design`/`Components` 仅被 Views 引用。无循环引用:领域层(Project/ProjectEntry/URLNormalizer/Source/ProjectStatus)不 import 任何上层。
