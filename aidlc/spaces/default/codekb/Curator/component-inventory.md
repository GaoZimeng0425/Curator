# Component Inventory — Curator

职责与依赖一览(文件路径均为仓库相对)。标题即 Scope of Analysis 中的组件名。

## CuratorApp(App 入口与组合根)
- 文件:`Curator/App/CuratorApp.swift`(69 行)
- 职责:`@main` 入口;持有并 environment 注入三个可观察对象;WindowGroup 主场景(首帧后延迟 150ms 扫描以规避 AppKit 重入崩溃)、「审阅」命令菜单(⌘1-3 状态快捷键、⌘R 重扫)、Settings 场景;启动自检参数处理(`--curator-dump-stats`/`--curator-autoquit`)
- 依赖:LibraryStore、UserStateStore、AppModel、ProjectStatus、MainSplitView、SettingsView、Design

## AppModel(UI 状态机)
- 文件:`Curator/App/AppModel.swift`(177 行,与 LibraryQuery、LibrarySection、ProjectSortOrder、TriageIntent 同文件)
- 职责:纯 UI 状态(分区/选中/搜索/标签过滤/排序);`view()` 实现"点开即已阅"邮件契约;`triage()` 写状态后在收件箱自动跳下一条
- 依赖:UserStateStore、LibraryStore、LibraryQuery、ProjectStatus、LibrarySection

## LibraryQuery(查询层)
- 文件:`Curator/App/AppModel.swift`(纯函数枚举)
- 职责:分区成员判定、搜索(含笔记)、标签过滤、三种排序、收件箱计数、标签频次、收件箱浏览快照列表(`inboxVisitList`)
- 依赖:Project、UserStateStore、ProjectStatus、Source

## LibraryStore(资料库镜像)
- 文件:`Curator/Stores/LibraryStore.swift`(141 行)
- 职责:三本手册的只读内存镜像;`scan()` 全量重扫(解析 → 归并 → 发布);目录监听挂载与 600ms 防抖重扫;诊断信息与隐私权限拒判;根目录持久化(UserDefaults);byKey 查找缓存
- 依赖:DailyReportParser、LibraryBuilder、DirectoryWatcher、Source、Project、UserDefaults/FileManager

## UserStateStore(用户状态库)
- 文件:`Curator/Stores/UserStateStore.swift`(109 行,含 `ProjectState` @Model)
- 职责:用户主观状态的内存字典 + SwiftData 持久化(autosave 关、变更即 save);状态/收藏/笔记/已阅/未读全部写路径;`inMemory` 注入口供测试
- 依赖:SwiftData(ModelContainer/ModelContext)、ProjectStatus

## DirectoryWatcher(目录监听)
- 文件:`Curator/Stores/DirectoryWatcher.swift`(23 行)
- 职责:单目录 VFS 写入事件监听(DispatchSourceFileSystemObject,.write,主队列);回调经 `MainActor.assumeIsolated` 进 store
- 依赖:Foundation(dispatch)

## DailyReportParser(日报解析器)
- 文件:`Curator/Parsing/DailyReportParser.swift`(405 行,最大文件)
- 职责:三源日报 md → `[ProjectEntry]`;两遍式(速览表 + 详情段,详情字段覆盖表格);同 URL 合并(BuilderIndex/EntryBuilder);格式容错(新旧 macOS、Android 纯表、PH 链接行、全角冒号、star 后缀 k/m);6 个静态文本工具函数
- 依赖:ProjectEntry、Source、URLNormalizer、Foundation(NSRegularExpression)

## Domain Models(领域模型)
- 文件:`Curator/Models/`(Project.swift 102 行、ProjectEntry.swift 65 行、ProjectStatus.swift 24 行、Source.swift 27 行、URLNormalizer.swift 19 行)
- 职责:`ProjectEntry`(单次收录记录 + 文件名日期解析)、`Project`(归并投影:最近非空字段、star/votes 取最大、标签首现去重、预计算 searchText、`keys.min()` 规范 id)、`LibraryBuilder`、`ProjectStatus`(四态 + triageOrder)、`Source`(三来源 + 手册目录名)、`URLNormalizer`(归并 key)
- 依赖:仅 Foundation;被 Parsing/Stores/App/Views 全层引用

## MainSplitView(主分栏)
- 文件:`Curator/Views/MainSplitView.swift`(93 行)
- 职责:NavigationSplitView(侧栏 190-215pt);收件箱分区切 ProjectListView、其余切 GalleryView;右缘抽屉式详情浮层(480pt、遮罩、Esc 关闭、切换动画);searchable 工具栏;排序菜单 + 重扫按钮
- 依赖:AppModel、LibraryStore、SidebarView、GalleryView、ProjectListView、ProjectDetailView、ProjectSortOrder、Components(EmptyStateView)

## SidebarView(侧栏)
- 文件:`Curator/Views/SidebarView.swift`(89 行)
- 职责:Mail 式分区列表(审阅/资料库/标签 top12/状态/收藏);收件箱计数行内尾随小字(规避 macOS List badge 吞点击)
- 依赖:AppModel、LibraryStore、UserStateStore、LibraryQuery、LibrarySection、Source、ProjectStatus

## GalleryView(画廊)
- 文件:`Curator/Views/GalleryView.swift`(57 行)
- 职责:自适应卡片网格(LazyVGrid,340-480);点击卡片开/关详情浮层;右键菜单;空态
- 依赖:AppModel、LibraryStore、UserStateStore、LibraryQuery、ProjectCard、ProjectContextMenu、EmptyStateView

## ProjectListView(收件箱列表)
- 文件:`Curator/Views/ProjectListView.swift`(141 行,含 ProjectContextMenu)
- 职责:收件箱队列列表;进入时对未阅成员做快照(已读行留列表);List 选中绑定走 `model.view`;非收件箱分区的通用列表回退;右键菜单(状态/未读/收藏/打开)
- 依赖:AppModel、LibraryStore、UserStateStore、LibraryQuery、ProjectRow、Components

## ProjectDetailView(详情浮层)
- 文件:`Curator/Views/ProjectDetailView.swift`(325 行)
- 职责:三 tab(概览/笔记/收录记录);头部(meta 条:来源/热度/定价/收录区间/更新)、状态分段控件(未定=清除)、收藏、打开菜单(GitHub/PH/官网);笔记编辑器 500ms 防抖保存;DeferredRender 骨架防点击延迟
- 依赖:AppModel、LibraryStore、UserStateStore、ProjectAvatar、SourceBadge、RichText、DeferredRender、LinkOpener、Design

## ProjectCard / ProjectRow(卡片与行)
- 文件:`Curator/Views/ProjectCard.swift`(111 行)、`Curator/Views/ProjectRow.swift`(96 行)
- 职责:画廊卡片(方片+名称+热度/日期+两行一句话+标签胶囊 2+N+多源圆点、悬停/选中描边)与收件箱行(未读琥珀点+半粗标题,双击开主链接);二者各含一份几乎相同的 `scoreView`(已知重复)
- 依赖:Project、ProjectState、ProjectAvatar、MultiSourceDots、Design、LinkOpener

## Shared Components(共享组件)
- 文件:`Curator/Views/Components.swift`(294 行)
- 职责:ProjectAvatar(Kingfisher 头像 + 首字母方片回退 + 状态圆点)、SourceBadge、MultiSourceDots、EmptyStateView(含隐私权限引导卡)、SystemSettings、RichText(行内 markdown)、DeferredRender(骨架屏)、LinkOpener
- 依赖:Kingfisher(KFImage)、Project、ProjectState、LibraryStore、URLNormalizer、Design、Source、ProjectStatus、AppKit

## SettingsView(设置)
- 文件:`Curator/Views/SettingsView.swift`(62 行)
- 职责:手册根目录选择(NSOpenPanel)/恢复默认;数据说明;最近扫描时间;诊断列表
- 依赖:LibraryStore、AppKit(NSOpenPanel)

## Design Tokens(主题令牌)
- 文件:`Curator/Theme/Design.swift`(66 行)
- 职责:DESIGN.md 的代码侧令牌——琥珀金强调色/星色、四状态色、三来源色(浅深双值动态色,静态缓存避免滚动期反复建 NSColor);`Color.dynamic`、`NSColor(hex:)` 扩展
- 依赖:SwiftUI、AppKit;被所有视图引用
