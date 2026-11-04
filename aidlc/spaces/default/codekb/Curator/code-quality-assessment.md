# Code Quality Assessment — Curator

## 测试覆盖状态

- **框架**:XCTest;20 个用例、5 个套件,全部 `@MainActor`,经 `UserStateStore(inMemory: true)` 隔离存储(无磁盘副作用)
- **覆盖面(按层)**:
  - URLNormalizer:1 用例(协议/www/.git/尾斜杠/大小写)— 完整
  - DailyReportParser:6 用例,三源格式 + 旧 macOS 格式 + 边界样例(全角冒号、尾斜杠合并、标签覆盖、`—` 空定价)+ star 解析 — 对格式容错行为锁得很实
  - LibraryBuilder:3 用例(跨源 URL 合并、GitHub 别名合并、不相关不合并)
  - LibraryQuery:6 用例(收件箱成员语义、分区过滤、搜索含笔记、标签频次、排序、收件箱浏览快照回归)
  - UserStateStore/AppModel:4 用例(状态生命周期、收藏笔记、点开即阅、标为未读 no-op)
- **缺口**:UI 层(Views/)零测试;`LibraryStore.scan()` 的目录遍历/权限拒绝路径未测(依赖真实文件系统);无 UI 测试/XCUITest
- **fixtures 策略**:真实日报节选作 bundle 资源(`CuratorTests/Fixtures/*.md`),测试随格式漂移失败——良好的契约测试实践
- **覆盖率配置**:absent(未开 xccov/覆盖率门禁,具体百分比未知)

## Lint / 格式化

- 无 SwiftLint / SwiftFormat 配置(仓库内无任何 lint 文件);风格靠人工维持(实测一致性较好:命名、注释密度、结构分区)

## CI/CD

- 无任何流水线(无 .github/workflows 等);验证完全依赖本地 `xcodebuild test -scheme Curator`。启动自检参数 `--curator-dump-stats`/`--curator-autoquit` 提供了一个轻量冒烟通道

## 文档质量

- 无 README;`DESIGN.md`(中文,v4「画廊主场」)是 UI/交互的需求侧规范,与 Theme/Design.swift 令牌一一对应
- 源内中文文档注释密度高、质量好:不只写"是什么",大量记录"为什么"与实测坑(如 CuratorApp.swift:18-20 启动 150ms 延迟的 AppKit 重入断言、AppModel.swift:105-108 收件箱快照语义、SidebarView badge 吞点击、定价字段不互相覆盖)
- 无架构文档(本 CodeKB 即首次系统化)

## 技术债(Tech Debt)

按影响排序;TODO/FIXME/HACK 标记:0 个。

1. **key 稳定性与存量状态耦合(隐性高危)**:用户状态挂在 `URLNormalizer.key` 派生的规范 key 上;改动归一化或 key 推导会让 SwiftData 存量状态失联。无迁移机制
2. **主线程同步全量解析**:`LibraryStore.scan()` 在 @MainActor 上同步读盘 + 正则解析所有 md(当前"毫秒级"是有意取舍,规模增长即卡顿源)
3. **`try!` 静态正则 × 5**(ProjectEntry.swift:63;DailyReportParser.swift:101/170/185/223):常量模式现下安全,编辑模式串即启动崩溃
4. **错误静默**:`UserStateStore.commit` 的 `try? context.save()` 吞保存错误(UserStateStore.swift:105);init 失败 `fatalError`(UserStateStore.swift:44)
5. **重复代码**:`scoreView` 在 ProjectCard 与 ProjectRow 几乎逐行重复(ProjectCard.swift:86-109 / ProjectRow.swift:71-94)
6. **render 重复计算**:GalleryView 的 `projects` 计算属性每次 body 求值跑两遍过滤+排序(GalleryView.swift:10-18,被 ForEach 与空态判断各引用一次;ProjectListView.swift:37 已示范 body 内 let 缓存的修法)
7. **格式耦合无版本**:解析器对三本手册 md 格式的容错靠正则 + fixtures 锁定,格式无版本号,上游改版只能靠测试红灯发现
8. **杂项**:硬编码默认根路径 `~/Documents/Learn/macos`(单人假设);Components.swift 单文件 7 组件 294 行;中文 UI 字符串直写、无本地化表;UI 无自动化测试标识(仅 .help 提示,无 accessibility identifier 约定)

## 综合评价

小而整洁的个人代码库:分层清晰(纯函数领域/查询层 + 薄 store + 声明式 UI)、注释质量高于平均水平、契约测试锁住了最脆弱的解析与收件箱语义。主要短板是工程配套(无 CI/lint/覆盖率/README)与少量已知性能/重复债,均可在后续 intent 中低成本补齐。
