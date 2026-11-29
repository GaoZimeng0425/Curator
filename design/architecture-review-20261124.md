# Curator 架构审核（2026-11-24）

> 审核范围：Swift 主应用、ShareExtension、extractor（TypeScript）、Android Reader、`build.sh`。
> 状态：**草稿，待修订**。本文是审核快照，不是决策记录；确认后的裁决请补进
> `design/requirements-20261105/requirements.md` 的决策记录表（该文件 §10 要求代码与文档同 commit 对齐）。

## 总体判断

架构意图清楚：md 文件树为事实来源、单一 `@MainActor` 写入者（`WikiLibrary`）、协议注入、
组合根集中在 `CuratorApp`。但实际存在四类系统性问题：

1. 旧架构整体未退役，新旧两套模型宇宙并存；
2. “事实来源”缺乏同步保障，且判重可竞态导致数据丢失；
3. 跨边界契约靠字符串约定而非类型/schema；
4. 文档与构建治理失同步，门禁可绕过。

---

## P0 — 影响正确性与安全

### P0-1 “文件树是唯一事实来源”实际上不成立

- `WikiLibrary` 明确写了「不轮询、不监听文件」（`Curator/Wiki/WikiLibrary.swift:7-9`）；
  `refresh()` 只在启动、切根、首次 MCP 请求、手动重试时调用
  （`Curator/Views/Wiki/WikiSceneView.swift:127-132`、`Curator/App/CuratorApp.swift:101-106`）。
- 唯一的 `DirectoryWatcher` 只挂在已死的旧 `LibraryStore` 上
  （`Curator/Stores/LibraryStore.swift:98-105`）。
- 需求文档 §4.1 要求 FSEvents 500ms 内可见；现状下外部编辑器 / Finder 改名 /
  CLI 直接改 md 都不会在 UI 出现。
- 指纹只比 path+mtime+size（`Curator/Wiki/DirectoryFingerprint.swift:17-37`），
  同大小同 mtime 粒度的修改会被跳过（`WikiLibrary.swift:64-67`）。
- 注释自相矛盾：`WikiLibrary.swift:63` 与 `DirectoryFingerprint.swift:3` 留着
  「每 2s 全量解析」的说法，`WikiSceneView.swift:8` 写「2s 轮询 + 窗口激活刷新」，
  但代码里没有任何 2s 定时器。

### P0-2 收录判重跨 `await`，可产生重复 id / 覆盖文件 / 内存与磁盘不一致

- `WikiCaptureService.submit` 在 `Curator/Wiki/WikiCaptureService.swift:59-61` 判重，
  `:86` await 元数据，`:120` 才 `library.create`。
- 两次并发提交同一 URL 会双双通过判重；`FileStore.create` 按 id 推导文件名且
  无条件写（`Curator/Wiki/FileStore.swift:74-85`），第二次覆盖第一次，
  内存里插入两条同 id 条目（`WikiLibrary.swift:91-93,191-194`），下次 `refresh()` 又丢一条。
- 测试中没有并发提交用例（仅 `CuratorTests/PreviewImageResolverTests.swift:112-114`
  有并发测试）。

### P0-3 多个写入者绕过库对象，跨进程文件无锁

- `WikiCaptureService.importImageBytes` 自建 `FileStore` 直接写图
  （`WikiCaptureService.swift:245-249`）。
- `WikiExporter.run` 在独立进程自建 `FileStore` 写 `_inbox/`
  （`Curator/Wiki/WikiExporter.swift:32-69`、`CuratorApp.swift:276-291`），
  可与运行中的应用撞同一 id 文件。
- `PendingProposalStore` 是 `@unchecked Sendable` + 无锁 read-modify-rewrite
  （`Curator/Wiki/PendingProposalStore.swift:22-83`）。
- `FileStore` 是 `nonisolated`（`FileStore.swift:8-10`），全部序列化只靠
  “调用方都在 MainActor”的约定——上面两处已破坏该约定。

### P0-4 两套并行 HTTP 引擎，安全护栏不对等且重复实现

- 回环通道 43180（`Curator/CaptureChannels/ChannelDirectoryStore.swift:15`）与
  tailnet 43181（`Curator/RemoteRead/RemoteReadServer.swift:23`）各自复制了
  bind / 连接状态机 / 响应构造 / token 生成 / 鉴权包装
  （`CaptureServer.swift:123-484` vs `RemoteReadEngine.swift:128-522`）。
- 关键差异：`/capture` 有 Host 头防 DNS rebinding（`CaptureServer.swift:227-287`），
  **tailnet 面没有 Host 检查**（`RemoteReadEngine.swift:259-304`），注释却声称两者一致。
- `/capture` 只需伪造 `X-Curator: 1` 头即可写入（代码自己承认头不是秘密，
  `CaptureServer.swift:228-232`）。
- 两个 token 都是明文 hex 落 0600 文件而非 Keychain
  （`ChannelDirectoryStore.swift:61-73`、`RemoteReadTokenStore.swift:74-84`），
  拿到即等于全库读写删（含 `/mcp` 的 delete 工具与远程 QR 的全能力）。
- 连接数组无上限（`CaptureServer.swift:135`、`RemoteReadEngine.swift:141`）。

### P0-5 构建链信任已提交的生成产物，门禁可一键绕过

- `extractor/content/extractor.ts` 被声明为“唯一规格源”，但运行时执行的是
  提交进 git 的压缩产物 `Curator/Resources/extractor-bundle.js`（45KB）。
- `build.sh:47-50` 的门 A′/A″ 只做 `tsc --noEmit` + vitest，
  **从不重建也不校验 bundle 新鲜度**——改 TS 所有门照样绿，shipped 的却是旧引擎。
- `project.yml` 是文档里的唯一真相，但 `build.sh` 直接编已提交的 pbxproj，
  不跑 `xcodegen generate`（`AGENTS.md:7`）。
- `./build.sh --skip-gates` 一个参数关掉全部门禁（`build.sh:13,29-69`）；
  Swift 覆盖率收集了但无阈值（`:41`）。

---

## P1 — 结构性 / 可维护性

### P1-6 旧架构整套留在生产二进制里，形成两个平行模型宇宙

- `project.yml:38` 把 `Curator/` 下所有 Swift 编进 app。以下在生产代码中**零调用者**，
  只活在测试里：`App/AppModel.swift:122`、`LibraryQuery` / `LibrarySection` /
  `ProjectSortOrder`、`Stores/{UserStateStore, LibraryStore, DirectoryWatcher}`、
  `Models/{Project, ProjectEntry, ProjectStatus, Source}`、`Parsing/DailyReportParser`、
  整个 `Curator/Migration/` 目录、`Ports/LibraryCorePort`。
- `ItemStore` / `LibraryItem` / `UserMark` 只剩 `--curator-export-wiki`
  一次性导出路径可达（`CuratorApp.swift:285-286`）。
- 两个根路径 key 并存：`wikiRootPath`（`WikiLibrary.swift:34`）vs
  `libraryRootPath`（`LibraryStore.swift:16`）。
- 需求 §7-R4 对“存量何时退役”至今未拍板——这正是后果。

### P1-7 Ports 层是伪抽象，依赖方向反了

- `Curator/Ports/LibraryCorePort.swift:24` 写的是
  `extension ItemStore: ItemStoring, UserMarking {}`——抽象层去适配具体实现。
- 所谓消费者（`Migration/MigrationRunner.swift:20`、`Wiki/WikiExporter.swift:33`、
  `CuratorApp.swift:285`）全部拿具体 `ItemStore`，没有任何地方把
  `any LibraryCorePort` 当约束用。
- C2 契约注释已迁走（`:26-30`）；文件顶部还写着“u1 拥有，u2/u4/u5/u6 消费”，
  与实际拓扑不符。

### P1-8 跨语言/跨运行时契约靠字符串手摇，无 schema、无版本

- 状态四值 `wants/tried/using/abandoned` 在至少 6 处独立硬编码：
  `Wiki/WikiItem.swift:6-20`、`MCP/WikiMCPToolDefinitions.swift:80`、
  `android/.../ui/AppViewModel.kt:77-84`、
  `android/.../ui/library/LibraryScreen.kt:399-405`、
  `android/.../ui/detail/DetailScreen.kt:520-555`、
  `Views/Wiki/WikiGridCard.swift:269-272`。
- 旧栈还有另一套语义相同的 `ProjectStatus`
  （`wantToTry/installed/inUse/dropped`，`Models/ProjectStatus.swift:4-24`），无转换层。
- Swift↔JS 桥接靠全局函数 `__curatorExtractArticle()` + JSON 字符串 + 手写 `Wire` 解码
  （`extractor/app-extractor-entry.ts:13-20`、`Curator/Capture/ArticleExtractor.swift:79,113-125`）。
- JS 产出 `faviconUrl` 却被 Swift 丢弃（`ArticleExtractor.swift:112`），
  同时 `MetadataFetcher` 又自己抓一遍 favicon——跨端做了无用功且规则无单一归属
  （B 站门控也在 Swift/Kotlin 各写一份，`WebViews.kt:163` 还记录过实际漂移 bug）。
- 任何字段改名只会静默降级为 nil。

### P1-9 同一业务被配置成 4 个实例，行为按入口分叉

- `CuratorApp.init` 建了 4 个 `WikiCaptureService`（`:62,91,99,122`），
  只有面板实例注入 `articleExtractor`，只有 HTTP 路径有 5s 预算和 wire 整形
  （`CaptureChannels/CaptureRequestPipeline.swift:73-118`）。
- 同一个 payload 从面板、拖拽、`/capture`、远程写、MCP create 进来，
  正文富化结果不同、来源记账散落四处（`.manual/.extension/.share`）。
- `move` 也在 MCP（`MCP/WikiMCPTools.swift:293-321`）和远程
  （`RemoteRead/RemoteReadServer.swift:272-299`）各实现一遍；
  路径校验有第三份（`WikiMCPTools.swift:274-283` vs `WikiSlug` / `FileStore.sanitizedDir`）。

### P1-10 视图层承担业务编排，错误被 `try?` 吞掉

- 视图直接持有具体 store：`@Environment(WikiLibrary.self)` 出现在至少 8 个 View，
  直接调 `toggleStar` / `delete` / `patch` 并把错误丢弃
  （`WikiListView.swift:52,236`、`WikiDetailView.swift:124,445,648`）。
- 视图直接发起带网络的 `captureService.submit`
  （`WikiQuickCaptureView.swift:160,181`、`WikiSceneView.swift:149`）；
  传输层反过来做领域校验和直接改库
  （`CaptureRequestPipeline.swift:42`、`RemoteReadServer.swift:272-299`）。
- `WikiListView.swift` 987 行、`WikiDetailView.swift` 922 行，属于 god view。
- 全局状态散落：`UserDefaults.standard` 直访 10+ 处；
  `"design.density"` / `"wiki.layout"` / `"remoteRead.enabled"` 等 key 在 App 与 View 各写一遍；
  `NotificationCenter` 当无类型事件总线（`CuratorApp.swift:180` → `WikiSceneView.swift:109`）；
  6 个可变 `.shared` 单例缓存被视图直接摸。

### P1-11 错误处理策略三套并存

- `FileStoreError` 带 `LocalizedError` 并上抛 alert，但 `WikiLibrary` 对
  `ensureLayout` / proposal remove 用 `try?`（`:51,86,279,286`），
  `imageData` 任何错误都吞成 nil（`:98-104`），`enrichBody` 静默让位
  （`WikiCaptureService.swift:133-142`）。
- 旧 `ItemStore` / `UserStateStore` 容器打不开直接 `fatalError`
  （`ItemStore.swift:48-51`、`UserStateStore.swift:43-45`）。
- 旧 `LibraryStore` 攒人类可读诊断字符串（`:51-95`）。
- Pulse 留痕只在 `ItemStore` 有（`Support/PulseLog.swift:17-27`），
  而日志查看器 UI 已退役（`:8`）——错误记下来了但用户看不到。

---

## P2 — 治理与清理

### P2-12 “唯一权威需求文档”已失去权威

- `design/requirements-20261105/requirements.md` 自称唯一权威，§10 要求
  “文档与代码不符必须在同一 commit 对齐”，但决策记录停在 2026-11-12。
- 之后的关键裁决全没入档：
  - 11-14「资料库只经应用修改、不轮询不监听」；
  - 11-16 网格/卡片模式复活（commit `7ade939`）——直接违背 R1「仅三栏 Wiki、不做卡片/瀑布」；
  - 11-23 工具栏分段（commit `59a9999`）；
  - 11-22 扩展壳退役与 extractor 化。
- 文档 §4.1 的 FSEvents 要求至今与代码相反。这类失同步会让任何“按文档重构”的动作直接走错方向。

### P2-13 其它债务

- 测试通过断言源码文本来固化退役状态
  （`CuratorTests/MigrationRunnerTests.swift:693,696,700` 检查 `app.contains(...)` 为 false），
  把死代码写进了测试契约。
- `withExtractionGuard` / `EXTRACTION_GUARD_MS` 是为已删除的浏览器扩展写的，
  shipped 路径从不调用，却被 `extractor/tests/extractor.test.ts:102-134` 钉死
  （`extractor/content/extractor.ts:11,24-37`）。
- `CuratorApp.init` 同时承担 8 个组件的组装、启动判定、参数解析、MCP 转发分支、
  退出清理（`Curator/App/CuratorApp.swift:51-152`）——组合根过重。
- Android 端 `AppViewModel.kt` 492 行承载连接/树/列表/详情/搜索/主题/写路径全部状态；
  状态 DTO 是手写的字符串契约，无生成 schema。
- 生成物混在源码树：`Curator.xcodeproj`、`extractor-bundle.js`、`Package.resolved`、
  690KB `default.profraw`（已 gitignore）。

---

## 建议的整改顺序

1. **先定“事实来源”语义**：要么实现 FSEvents/激活刷新并统一 `FileStore` 所有权
   （含图片与导出），要么在文档里明确“禁止外部写”并删掉误导性注释；
   同时给 `submit` 的判重→落盘加事务/串行门（actor 或 MainActor 同步判重）——
   这是唯一会静默丢数据的点。
2. **收口边界**：合并两套 HTTP 引擎，统一鉴权（Host 检查 + token 能力分离 + Keychain），
   删掉 `X-Curator: 1` 这种自声明写门槛；把状态枚举、Wire DTO 抽成单一定义，
   Swift / Kotlin / JS 共用生成产物。
3. **执行 R4 退役**：删掉旧栈与 Phantom Ports，只保留一次性的
   `--curator-export-wiki` 工具（可拆成独立 target）；清掉散落的 UserDefaults key 和通知总线。
4. **治理对齐**：`build.sh` 加入 `xcodegen generate` + bundle 重建/新鲜度校验，
   去掉正式路径的 `--skip-gates`；把 11-14 之后的所有裁决补进 requirements 决策记录，
   代码注释与文档同 commit 更新。

## 后续动作（可勾选，供用户编辑）

- [ ] P0-1 确定同步策略：watch vs 禁止外部写；清理矛盾注释
- [ ] P0-2 判重竞态：加串行门 + 并发回归测试
- [ ] P0-3 统一 FileStore 所有权 / PendingProposalStore 加锁
- [ ] P0-4 合并 HTTP 引擎 + 鉴权模型 + token 入 Keychain
- [ ] P0-5 构建门禁：xcodegen + bundle freshness + 去掉 skip-gates 正式路径
- [ ] P1-6 R4 退役清单与删除 commit
- [ ] P1-7 删除/重写 Ports 层
- [ ] P1-8 状态枚举与 Wire DTO 单一来源
- [ ] P1-9 收敛 CaptureService 实例数量与行为差异
- [ ] P1-10 视图→store 边界与错误处理
- [ ] P1-11 统一错误策略
- [ ] P2-12 补决策记录（11-14 起）
- [ ] P2-13 杂项清理
