# Developer Code Scan — Curator

Sensors: on. Learnings: on. Summary Confirmation: on. Plan Approval: on. Collaborators: off. Protocol modules: ensemble, learnings, summary, sensors.

## Developer Code Scan Results

### Scan Coverage
- **Analyzed deeply**:
  - `project.yml`(XcodeGen 配置,构建/目标/依赖的唯一事实来源)
  - `DESIGN.md`(设计规范 v4,UI 的需求侧文档)
  - `.gitignore`
  - `Curator/`(全部 16 个 Swift 源文件逐行读完:App/、Models/、Parsing/、Stores/、Theme/、Views/ 六个子目录 + Info.plist)
  - `CuratorTests/CuratorTests.swift`(全部测试,20 个用例)
  - `CuratorTests/Fixtures/`(5 个日报样例文件,覆盖三源格式 + 旧格式 + 边界)
- **Skimmed only**:
  - `Curator.xcodeproj/project.pbxproj`(XcodeGen 生成物,仅核对头部与 project.yml 的一致性,objectVersion 77)
  - `Curator.xcodeproj/xcshareddata/xcschemes/Curator.xcscheme`(共享 scheme,内容与 project.yml schemes 段一致)
- **Left out**:
  - `.claude/`、`.zcode/`、`aidlc/`、`.git/`、`.mcp.json`(AI-DLC 自身安装/工作区,非本人代码)
  - `.dd/`(.gitignore 忽略的 Xcode 派生数据)
  - `Curator.xcodeproj/xcuserdata/`(.gitignore 忽略的用户数据)

### Packages Found
- Curator — application(target)— Swift/SwiftUI — macOS 藏品画廊应用:只读解析三本手册日报 md,归并成统一项目库,叠加用户状态(状态/收藏/笔记)
- CuratorTests — unit test bundle(target)— Swift/XCTest — 解析器、归并、查询、用户状态库的纯逻辑层测试

### Build System
- **Type**: XcodeGen(`project.yml` 生成 `Curator.xcodeproj`;Swift Package 依赖经 SPM 解析)
- **Config Files**: `project.yml`、`Curator/Info.plist`(由 project.yml 属性注入)、`Curator.xcodeproj/project.pbxproj`(生成物)、`Curator.xcodeproj/xcshareddata/xcschemes/Curator.xcscheme`
- **Build Dependencies**: Curator → Kingfisher(SPM 远程包);CuratorTests → Curator(TEST_HOST 挂宿主 app,BUNDLE_LOADER 注入;Fixtures 目录以 resources buildPhase 打进 bundle)
- **关键构建设置**: Swift 6.0;`SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`(app)/ `nonisolated`(tests);`SWIFT_APPROACHABLE_CONCURRENCY: YES`;deployment target macOS 15.0;签名 `octok-dev`;bundle `dev.curator.Curator`,版本 0.1.0(1)

### APIs Discovered
- 解析器契约(internal)— `Curator/Parsing/DailyReportParser.swift` — 1 入口 `parse(markdown:fileName:source:) -> [ProjectEntry]` + 6 个静态工具函数(firstLink/allLinks/allURLs/parseStar/parseLeadingInt/parseLeadingDate)
- 归并契约(internal)— `Curator/Models/Project.swift` — `LibraryBuilder.buildProjects(from:)`(主链接 key + GitHub 别名 key 并查集式归并)
- URL 规范化(internal)— `Curator/Models/URLNormalizer.swift` — `key(_:)`(去协议/www/尾斜杠/.git、小写)
- 查询层(internal,纯函数)— `Curator/App/AppModel.swift` — `LibraryQuery` 5 个入口(projects/matches/inboxCount/tagCounts/inboxVisitList)
- 存储接口(internal)— `Curator/Stores/` — `LibraryStore`(scan/startWatching/project/summaryDescription)+ `UserStateStore`(8 个读写方法,SwiftData 持久化)
- 外部集成 — GitHub 头像 URL 约定 `https://github.com/{owner}.png?size=N`(只读拉取,Kingfisher);`NSWorkspace.open` 打开外链;`UserDefaults` key `libraryRootPath`;`x-apple.systempreferences` 隐私设置跳转。无 REST/网络 API

### Frameworks & Libraries
- SwiftUI — 系统(macOS 15 SDK)— 全部 UI(NavigationSplitView、LazyVGrid、 searchable、CommandMenu、Settings 场景)
- SwiftData — 系统 — `ProjectState` @Model 持久化用户状态
- Observation — 系统 — @Observable(LibraryStore/UserStateStore/AppModel)
- AppKit — 系统(桥接)— NSWorkspace、NSColor、NSOpenPanel、DispatchSource(VFS 监听)
- Kingfisher — 8.0.0 起(from: "8.0.0",SPM)— 唯一第三方依赖,KFImage 加载 GitHub 头像(降采样、缓存、淡入)
- XCTest — 系统 — 20 个测试用例

### Test Coverage
- **Test Directories**: `CuratorTests/`(测试源 + Fixtures/ 资源目录,5 个 .md 样例)
- **Test Frameworks**: XCTest;全部 @MainActor,通过 `UserStateStore(inMemory: true)` 隔离存储
- **Coverage Config**: absent(无 xccov/coverage 配置,无覆盖率测量)
- **用例分布**: URLNormalizer 1、DailyReportParser 6(三源格式 + 旧格式 + 边界 + star 解析)、LibraryBuilder 3(跨源合并/GitHub 别名合并/不相关不合并)、LibraryQuery 6(收件箱成员/分区过滤/搜索/标签/排序/收件箱浏览快照回归)、UserStateStore 4(状态生命周期/收藏笔记/点开即阅/标为未读)

### Code Quality Indicators
- **Linting**: 无配置(仓库内无 .swiftlint.yml / .swiftformat);风格靠人工一致
- **CI/CD**: 无(无 .github/、.gitlab-ci 等任何流水线文件)
- **Documentation**: 无 README;`DESIGN.md` 为设计规范(中文,v4「画廊主场」);源码内中文文档注释密度高、质量好(几乎每个类型/关键函数都有"为什么"注释,如 AppModel.swift:105-108 收件箱快照语义、CuratorApp.swift:18-20 启动延迟 150ms 的 AppKit 重入规避)
- **命名/函数/错误处理/重复/死代码 快评**: 命名清晰(good);函数普遍短小单一(good);错误处理分层(解析层容错 good,存储层 `try? context.save()` 静默吞错 fair);重复(fair,ProjectCard 与 ProjectRow 的 scoreView 复制粘贴);死代码(未发现,无 TODO/FIXME/HACK 标记)

### Technical Debt Signals
- `try!` 静态正则 × 5(ProjectEntry.swift:63、DailyReportParser.swift:101/170/185/223)— 模式为常量,现下安全,但编辑模式即成崩溃点
- `UserStateStore.init` 容器打开失败直接 `fatalError`(UserStateStore.swift:44)
- `commit()` 用 `try? context.save()` 吞掉保存错误(UserStateStore.swift:105)
- `LibraryStore.scan()` 同步全量解析在主线程(LibraryStore.swift:49)— 当前规模毫秒级,手册增长后是主线程卡顿源
- GalleryView 的 `projects` 计算属性在 body 内被引用两次 = 每次 render 跑两遍过滤+排序(GalleryView.swift:10-18/30/51;ProjectListView 已用 body 内局部 let 修过同类问题,GalleryView 未修)
- ProjectCard 与 ProjectRow 的 `scoreView` 几乎逐行重复(ProjectCard.swift:86-109 vs ProjectRow.swift:71-94)
- 硬编码默认根路径 `~/Documents/Learn/macos`(LibraryStore.swift:41,单人工具假设)
- 解析器与三本手册的 md 格式强耦合(正则容错 + fixtures 锁行为),格式漂移只能靠测试兜底,无格式版本号
- Components.swift 单文件混装 7 个组件 + 2 个工具枚举(294 行)
- UI 层零测试(测试全部落在纯逻辑层;AppModel 有间接覆盖)

## Handoff Summary
- **Intent-relevant finding**(intent: unified-library):「统一资料库」管线已端到端存在——三源日报 → `DailyReportParser.parse` → `URLNormalizer.key` 规范化 → `LibraryBuilder.buildProjects`(主链接 key + GitHub 别名 key 归并,Curator/Models/Project.swift:67-101)→ `LibraryQuery` 分区/搜索/排序 → 画廊/收件箱 UI;用户状态经 `UserStateStore` 挂在项目规范 key(`keys.min()`,Project.swift:31)上,与 md 重扫解耦。扩展第四来源需同时动 `Source` 枚举(`handbookDirectoryName`,Source.swift:19-25)与解析器的表格列识别(DailyReportParser.swift:144-166);`LibraryStore.scan()` 全量重建、幂等,新增逻辑须保持这一性质
- **Risks / follow-up**:
  - 用户状态挂载 key = 规范 URL 的字典序最小值;任何改动 `URLNormalizer.key` 或 key 推导顺序都会让既有 SwiftData 状态"失联"(看似丢失),后续单元若碰归并逻辑必须保 key 稳定
  - Swift 6 默认 MainActor 隔离(app target),测试 target 为 nonisolated;新代码的隔离注解要跟着 target 约定走
  - 无 CI、无 lint、无覆盖率测量——变更验证只能靠本地 `xcodebuild test`(scheme: Curator)
  - 收件箱"邮件契约"(点开即已阅、浏览期快照成员不变)是隐性产品语义,AppModel.swift:105-108 与 LibraryQueryTests.testInboxVisitListKeepsReadItems 已把它钉死,重构列表/收件箱时不可破坏
