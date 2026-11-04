# API Documentation — Curator

无对外网络 API(无 REST/GraphQL)。本文档记录应用对外的系统集成面与内部模块契约。

## 外部集成面(External Surfaces)

| 面 | 位置 | 契约 |
|---|---|---|
| 文件系统(读) | `LibraryStore.scan()`(Curator/Stores/LibraryStore.swift:49) | 只读扫描 `<root>/{handbook,android-handbook,producthunt-handbook}/` 下匹配 `^\d{4}-\d{2}-\d{2}\.md$` 的文件,UTF-8;永不写 |
| GitHub 头像(只读 HTTP) | `ProjectAvatar.ownerAvatarURL`(Curator/Views/Components.swift:17) | `https://github.com/{owner}.png?size=N`,owner 取自仓库 URL 第二段;Kingfisher 拉取(降采样、离线回退首字母方片) |
| 外链打开 | `LinkOpener.open`(Components.swift:290) | `NSWorkspace.shared.open(URL)`,主链接/GitHub/官网/PH 页 |
| 系统设置跳转 | `SystemSettings.openPrivacyFilesAndFolders`(Components.swift:213) | `x-apple.systempreferences:…Privacy_AppBundles` |
| UserDefaults | `LibraryStore.rootURL`(LibraryStore.swift:16-26) | key `libraryRootPath`,存根目录路径;didSet 即持久化并重扫 |
| 启动参数 | `CuratorApp.handleLaunchArguments`(CuratorApp.swift:56) | `--curator-dump-stats` 打印解析统计;`--curator-autoquit` 2 秒后退出(冒烟自检) |

## 内部契约(Internal APIs)

### 解析器契约 — `DailyReportParser`

- 入口:`static func parse(markdown: String, fileName: String, source: Source) -> [ProjectEntry]`(Curator/Parsing/DailyReportParser.swift:18)。fileName 用于收录日(`ProjectEntry.date(fromFileName:)`,文件名日期是唯一可靠来源)。同 URL 的表格行与详情段合并为一条,保持首现顺序
- 输入格式容错:两代 macOS 格式(标题带/不带链接、URL 回填自「仓库」字段)、Android 纯表格、PH 链接行;半/全角冒号、www 前缀、.git 后缀、尾斜杠
- 工具函数(静态、internal):`firstLink(in:)`、`allLinks(in:)`、`allURLs(in:)`、`parseStar(_:) -> (display, value)?`、`parseLeadingInt(_:)`、`parseLeadingDate(_:)`

### 归并契约 — `LibraryBuilder` / `URLNormalizer`

- `URLNormalizer.key(_ raw: String) -> String`:去协议头、去 www 前缀、去尾斜杠、去 .git 后缀、整体小写。**这是归并与用户状态挂载的唯一事实,稳定性不可破坏**
- `LibraryBuilder.buildProjects(from entries: [ProjectEntry]) -> [Project]`(Curator/Models/Project.swift:68):按主链接 key 与 GitHub 别名 key 归并;`Project.id` = `keys.min()`(与扫描顺序无关);条目按收录日升序、同日按来源名排序

### 存储接口 — `LibraryStore`(只读镜像)

- `scan()` / `startWatching()` / `project(_ key:) -> Project?`
- 只读状态:`projects: [Project]`、`entryCount`、`lastScanAt`、`diagnostics: [String]`、`permissionDenied: Bool`、`rootURL: URL`(可写,触发重扫)、`summaryDescription: String`

### 存储接口 — `UserStateStore`(用户状态)

- 读:`state(_:) -> ProjectState?`、`status(_:)`、`isFavorite(_:)`、`isTriaged(_:)`
- 写:`setStatus(_:for:)`、`clearStatus(for:)`、`markTriaged(_:)`、`markUnread(_:)`、`toggleFavorite(_:)`、`setNote(_:for:)`(变更即 `context.save()`)
- 持久化:SwiftData `ProjectState`(@Attribute(.unique) key、statusRaw、favorite、note、triagedAt、statusChangedAt、modifiedAt);`init(inMemory: Bool = false)` 供测试注入内存库
- 语义:状态挂 key 不挂条目;清除状态不回收件箱;markUnread 仅清 triagedAt

### 查询层 — `LibraryQuery`(纯函数)

- `projects(section:projects:states:search:tag:sort:) -> [Project]`:分区成员判定 + 标签过滤 + 小写搜索(searchText 或笔记)+ 三种排序(收录时间/热度=starValue??votes/名称)
- `matches(section:project:states:)`、`inboxCount(_:states:)`、`tagCounts(_:)`(频次降序、并列字母序)
- `inboxVisitList(snapshot:projects:states:search:)`:收件箱浏览期列表,成员 = 进入时快照、顺序 = 快照序——绝不能先按未读过滤(隐性契约,测试钉死)

### UI 状态机 — `AppModel`

- 属性:`section: LibrarySection`、`selectedKey: String?`、`searchText`、`tagFilter`、`sortOrder`
- 方法:`view(_ key:states:)`(选中即已阅)、`triage(_ intent:library:states:)`(写状态后收件箱内自动跳下一条未审)

### 主题 — `Design`

- `accent`/`starColor` 常量、`statusColor(_:)`/`sourceColor(_:)` 映射;`Color.dynamic(light:dark:)`、`NSColor(hex:)` 扩展
