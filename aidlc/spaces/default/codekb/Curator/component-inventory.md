# Component Inventory — Curator

> 标题（### 行）即组件名，与 reverse-engineering-timestamp.md 的 Scope of Analysis `components` 逐字一致。

### WikiLibrary
- **职责**：资料库运行时（`Curator/Wiki/WikiLibrary.swift`）——文件树的内存投影与全套增删改；version 计数驱动 filtered/tree/topTags memo；stat 指纹（DirectoryFingerprint）跳扫优化 refresh；持 scope/query/selectedID UI 状态；`imageData(id:)` 为远程只读面提供库内图片字节（FileStore 安全化解析，v0.2.0 唯一新增读方法）。
- **依赖**：FileStore、PendingProposalStore、WikiQuery、WikiTree、FrontmatterCodec（经 FileStore）。

### FileStore
- **职责**：唯一写盘面（`Curator/Wiki/FileStore.swift`）——scan 全量解析 .md、create/update/move/delete（废纸篓）、图片导入（images/&lt;id&gt;.&lt;ext&gt;，扩展名白名单）；相对路径安全化（拒绝绝对路径与 `..`）；原子写。
- **依赖**：FrontmatterCodec、WikiSlug。

### FrontmatterCodec
- **职责**：frontmatter YAML 子集编解码（`Curator/Wiki/FrontmatterCodec.swift`）——已知键序钉死、未知键原样保留、多格式日期解析、字面块。
- **依赖**：WikiItem/ItemStatus/ItemType/WikiSource 值类型。

### WikiQuery
- **职责**：查询纯函数（`Curator/Wiki/WikiQuery.swift`）——scope（all/starred/inbox/directory/tag）、多词 AND 加权搜索、topTags、timeBands（备忘录式日期分节）；`directoryMatches` 同时服务 Mac 侧栏与 /api/v1/items 的 dir 过滤。
- **依赖**：WikiItem（纯值）。

### WikiTree
- **职责**：目录树构建纯函数（`Curator/Wiki/WikiTree.swift`）——从条目 path 推层级与计数（_inbox 不入树）；/api/v1/tree 同口径投影。
- **依赖**：无（纯函数）。

### WikiCaptureService
- **职责**：收录编排（`Curator/Wiki/WikiCaptureService.swift`）——识别 → canonicalKey 判重 → 元数据抓取合并（显式传入优先、接口只补空缺）→ B 站 canonical 二段判重 → 落 _inbox → 正文异步回填（enrichBody）；HTTP 通道实例不注入提取器（5s 预算），面板实例注入 WebArticleExtractor。
- **依赖**：WikiLibrary、MetadataFetching、ArticleExtracting（可选注入）。

### MetadataFetcher
- **职责**：全应用 U2 侧唯一出网点（`Curator/Capture/MetadataFetcher.swift`）——通用 head 区提取 / GitHub API 三 GET / B 站 view API（b23 短链解析）三分支；GET-only、重定向 ≤5、字节封顶、两层超时；favicon 独立降级。
- **依赖**：HeadMetadataParser、BilibiliVideoLink、GitHubRepoDetection、CaptureLogging。

### CaptureServer
- **职责**：回环 HTTP 服务（`Curator/CaptureChannels/CaptureServer.swift`）——NWListener 引擎（队列封闭）+ MainActor 编排（Host 白名单/通道头/5s 预算/零业务铁律）；start 写 channel.json、stop 删；degraded 两态。**只绑 127.0.0.1**（BR3.4/NFR7.7）。
- **依赖**：MultipartParser、ChannelDirectoryStore、WikiCaptureSubmitting、mcpHandler（WikiMCPServer 装配）。

### MultipartParser
- **职责**：单遍流式 multipart 状态机（`Curator/CaptureChannels/MultipartParser.swift`）——白名单部件、image 10MB/payload 1MB 途中即抛、定界符前缀 holdback。
- **依赖**：CapturePayload（finish 于 MainActor 定形）。

### ChannelDirectoryStore
- **职责**：channel.json 读写（`Curator/CaptureChannels/ChannelDirectoryStore.swift`）——主端点 App Support、App Group 尽力镜像；原子写 + 0600；App Group id 与固定端口常量（ChannelConstants）共源。
- **依赖**：无（纯文件 IO，双进程共源编译）。

### ImageStore
- **职责**：图片库（`Curator/CaptureChannels/ImageStore.swift`）——不透明 ref、解码校验、同卷原子落盘、同步缩略图（560px PNG）、读取面永不抛错；旧画廊路径的 ImageStoring/ImageReading 协议符合边。
- **依赖**：ThumbnailGenerator（CGImageSource）。

### RemoteReadAPI（v0.2.0 新增）
- **职责**：远程只读面六文件（`Curator/RemoteRead/`）——`RemoteReadServer`（MainActor 编排：幂等 start/stop、五端点读 WikiLibrary、token 再生换入、degraded 原因呈现）、`RemoteReadEngine`（NWListener GET-only 引擎 + `TailnetInterface` 100.64.0.0/10 发现，head 收完即路由、401 先于路由）、`RemoteReadRouter`（路由纯函数：五端点分派、分页钳制 50/200、dir 安全化、id 形状先挡）、`RemoteReadModels`（DTO 与 paginate 纯函数，JSON 形状唯一事实源）、`RemoteReadTokenStore`（256bit token 生成/0600 落盘/再生成即吊销）、`RemoteReadPairing`（QR 载荷 {v,host,port,token} + CIQRCodeGenerator 生成）。零写路径（FR1.5），与 CaptureServer 完全独立（不共享端口/路由/token）。
- **依赖**：WikiLibrary（tree/items/item/search/imageData）、WikiQuery、WikiTree、WikiSlug、TokenComparison。

### AndroidReader（v0.2.0 新增）
- **职责**：Android 只读客户端（`android/`，Kotlin/Compose，:app 单模块）——`ConnectionPayload`（QR 载荷容错解析）+ `ConnectionStore`（DataStore 三键持久化）+ `ApiFactory`/`ReadApi`/`LibraryRepository`（Retrofit 数据面，异常折叠 LibraryError 四类）+ `Pagination` 游标纯函数；UI：`AppViewModel`（状态唯一事实源）、`AppRoot`（WindowSizeClass 分流手机 NavHost/pad 双栏）、ConnectScreen（zxing 扫码 + 手动粘贴）、LibraryScreen（目录树抽屉 + 滚动分页）、DetailScreen（元数据/markdown/B 站 iframe/原文 WebView 切换）、SearchScreen；Theme（Grok 风深色令牌）。零写路径、无离线副本。
- **依赖**：Compose BOM/Material3、Retrofit/okhttp/kotlinx-serialization、Coil、zxing-android-embedded、compose-richtext、DataStore Preferences、WindowSizeClass。

### WikiMCPServer
- **职责**：应用内 JSON-RPC 服务（`Curator/MCP/WikiMCPServer.swift`）——双代际判定与校验、initialize/discover/tools 方法、`--mcp` 进程模型（不可用实例兜底 + stdin 循环）。
- **依赖**：WikiMCPToolDefinitions、WikiMCPTools、WikiMCPForwarder、WikiLibrary、WikiCaptureService。

### WikiMCPTools
- **职责**：10 工具实现（`Curator/MCP/WikiMCPTools.swift` + WikiMCPToolDefinitions schema + AgentManual 手册）——markdown 进出、错误前缀、cover 校验、id 归一。
- **依赖**：WikiLibrary、WikiCaptureService、WikiQuery、WikiTree、URLFixup。

### WikiMCPForwarder
- **职责**：`Curator --mcp` 转发端（`Curator/MCP/WikiMCPForwarder.swift`）——读 channel.json（App Support 主端点）+ pid 存活探测 + 原样 POST /mcp（X-Curator-Token、120s 超时）。
- **依赖**：ChannelDirectoryStore。

### ShareExtension
- **职责**：分享菜单收录（`ShareExtension/`）——载荷转换（URL>图片>文本）、类型预览（共源）、单次 POST、失败四态映射与「打开 Curator」出口；沙盒进程，回环 client 唯一授权网络面。
- **依赖**：ChannelDirectoryStore、CapturePayload/CaptureTypeInference 等 6 共源文件（project.yml membership）。

### ExtractorBundle
- **职责**：共享正文提取引擎（`extractor/` npm 包）——Readability+turndown+微信懒图+64 字下限+3s 守卫；rolldown 打 IIFE（`scripts/build-extractor.sh`）为 `Curator/Resources/extractor-bundle.js`；2026-11-22 起只剩 App 一个消费方（扩展壳已删并随 v0.2.0 提交收口）。
- **依赖**：@mozilla/readability、turndown（生产）；vitest/jsdom/rolldown/tsc/prettier（开发）。

### QuickCapturePanel
- **职责**：快捷收录面（`Curator/Views/Wiki/QuickCaptureCenter.swift` + `QuickCapturePanel.swift` + `WikiQuickCaptureView.swift`）——Spotlight 式非激活玻璃 NSPanel（失焦即收、Esc 收起）；单输入框 + 剪贴板/前台浏览器预填（`requestBegin(seed:title:)`）；↩ 收下 ⌥↩ 连收；收录即收面板、结果交 ToastCenter。
- **依赖**：WikiCaptureService、ToastCenter、MainWindowPresenter（环境注入）。

### GlobalHotkeyCenter
- **职责**：Carbon 全局热键（`Curator/Hotkey/GlobalHotkeyCenter.swift`）——RegisterEventHotKey 注册、偏好存 UserDefaults（⌘⇧C 默认 + ⌘⇧V/⌥C 预设）、改键重注册失败回滚；回调链全同步。
- **依赖**：Carbon HIToolbox、QuickCaptureCenter。

### WebArticleExtractor
- **职责**：App 内正文提取（`Curator/Capture/ArticleExtractor.swift`）——离屏 WKWebView（JS 开、nonPersistent、独立实例）加载页面 → 注入 bundle → 同步求值；8s 载入 + 500ms 沉降 + 12s 总预算三路竞速；运行时开关（UserDefaults）。
- **依赖**：extractor-bundle.js（Bundle.main 资源）、ArticleExtractorLogic 纯逻辑、BilibiliVideoLink（门控）。

### FrontmostSource
- **职责**：前台浏览器读取（`Curator/Capture/FrontmostSource.swift`）——AX 主路（AXManualAccessibility + WebArea 爬树 + BFS 兜底）+ AppleScript 兜底（Safari front document / Chromium active tab）；浏览器名单与标题清洗纯逻辑可单测；热键回调注入缝 `frontmostReader`（测试钉死剪贴板路径）。
- **依赖**：AppKit/ApplicationServices；Info.plist 声明 NSAppleEventsUsageDescription。

### WikiSceneUI
- **职责**：三栏/网格主界面（`Curator/Views/Wiki/`，`WikiSceneView.swift` 为骨架）——侧栏（目录树/标签/星标/待整理/待确认入口）、列表（卡片+吸顶时间分节）与网格（预览图卡片+右侧详情浮层）双布局、详情（编辑/状态四段/正文|原文胶囊分段）、markdown 渲染（cmark-gfm→WKWebView，CSP 禁脚本）、拖拽收录、场景键盘（↑↓↩ Esc）、B 站内嵌播放器、原文查看器、ToastCenter 玻璃浮窗。
- **依赖**：WikiLibrary、WikiCaptureService、ThemeDesign、SupportCaches、Kingfisher、MarkdownHTML。

### SettingsUI
- **职责**：系统设置式偏好（`Curator/Views/SettingsView.swift` + `SettingsPanes.swift`）——五分类：外观（列表密度）、资料库（根目录/访达定位/更改）、收录（全局热键/正文提取开关/辅助功能授权态）、MCP（`claude mcp add curator -- <exe> --mcp` 命令拷贝）、远程只读（开关→服务生命周期、监听地址/degraded 原因、配对二维码、token 展示与再生成吊销）。
- **依赖**：WikiLibrary、GlobalHotkeyCenter、RemoteReadServer、RemoteReadPairing、ArticleExtractorLogic。

### ThemeDesign
- **职责**：设计令牌单一来源（`Curator/Theme/Design.swift`，702 行）——颜色/字阶/间距/圆角/尺寸/动效/密度（compact/regular）全部具名 token；视图层禁魔法数。

### SupportCaches
- **职责**：旁路缓存与留痕（`Curator/Support/`）——LogoStore（favicon 落 `Caches/Curator/logos`，魔数嗅探、同 host 单 live、惰性补抓同域 /favicon.ico、会话内不重复出网）、PreviewImageResolver（actor：预览图地址解析记 `Caches/Curator/preview-urls`、7 天 miss TTL、并发 4、in-flight 合并）、PulseLog/PulseCaptureLog（Pulse 本地错误留痕，零网络）。
- **依赖**：HeadMetadataParser（previewImageURL）、Pulse。

### LegacySwiftDataCore
- **职责**：旧代 SwiftData 核心与迁移（`Curator/Models/` + `Curator/Stores/` + `Curator/Migration/` + `Curator/Parsing/` + `Curator/Ports/` + `Curator/Wiki/WikiExporter.swift` + `AppModel.swift`）——ItemStore（@Model LibraryItem/UserMark 统一资料库）、UserStateStore/LibraryStore（三手册镜像 + VFS 监听）、DailyReportParser、MigrationRunner（检测即迁+差异清单+幂等）、WikiExporter（一次性导出 `--curator-export-wiki`）、LibraryCorePort 契约 C1。正常运行路径不触碰，仅迁移/导出/冷备。
- **依赖**：SwiftData、FileStore/ImageStore（导出侧）、URLNormalizer（新旧共用）。

### BuildPipeline
- **职责**：构建与发布（`project.yml` + `build.sh` + `scripts/build-extractor.sh`）——XcodeGen 三 target + 共源 membership + SPM 三依赖；发布流水线：门 C（swiftformat lint + extractor prettier）→ 门 D（swiftlint）→ 门 A（xcodebuild test 全量）→ 门 A′（tsc --noEmit）→ 门 A″（vitest --coverage）→ archive（无签名）→ 导出 .app → codesign 真签名（统一的苹果开发证书，先 appex 后 app）→ DMG（keep-last 轮换）→ 装 /Applications → 冒烟（--curator-dump-stats --curator-autoquit，60s 看门狗）→ 重启正式实例（不误杀 --mcp 转发进程）。**android/ 不在此流水线内**（gradle 独立门）。
- **依赖**：xcodegen/xcodebuild/swiftformat/swiftlint/npm 工具链；版本 = 最后 git tag（v0.2.0），build = commit 数（39）。
