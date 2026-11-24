# Code Structure — Curator

## 包/模块组织（仓库根）
- `Curator/` — 主应用 target（SwiftUI，按功能域分目录，feature-first）
- `ShareExtension/` — 分享扩展 target（3 个源文件 + entitlements + Info.plist）
- `CuratorTests/` — 单元测试 target（38 文件 + `Fixtures/` 日报样本）
- `CuratorUITests/` — UI/audit 测试 target（2 文件）
- `extractor/` — npm 子包（TypeScript 提取引擎；`content/extractor.ts` 规格 + `app-extractor-entry.ts` App 入口 shim + `tests/`）
- `android/` — Android 只读客户端工程（v0.2.0 新增）：Gradle 单模块 `:app`，applicationId `dev.curator.reader`，minSdk 26 / target/compile 36，debug-only 自用 sideload
- `scripts/build-extractor.sh` — extractor → `Curator/Resources/extractor-bundle.js` 打包脚本
- `project.yml` / `build.sh` / `.swiftformat` / `.swiftlint.yml` / `DESIGN.md` / `AGENT-FLOW-SKELETON.md` / `README.md` — 构建与规范根文件
- `design/` — 设计过程文档（线稿/规范/评审，非代码）
- 已删（已随 v0.2.0 提交收口）：`extension/`（WXT 浏览器扩展整目录）、`Curator/CaptureChannels/ExtensionPairingModel.swift`、`PairTokenStore.swift`

## 主应用目录与文件分类
- `Curator/App/`（Configuration）：`CuratorApp.swift`（组合根：装配 WikiLibrary/WikiCaptureService/CaptureServer/RemoteReadServer/MCP/热键/面板/toast，处理 `--mcp`/`--curator-*` 启动参数，远程只读随 UserDefaults `remoteRead.enabled` 自启）、`AppModel.swift`（旧代 UI 纯状态，遗留）
- `Curator/Wiki/`（Model/Repository，核心域）：`WikiLibrary`（运行时投影 + `imageData` 只读图片字节入口）、`WikiItem`/`WikiID`/`WikiSlug`（值类型与 id 推导）、`FileStore`（唯一写盘面）、`FrontmatterCodec`（YAML 子集编解码）、`WikiQuery`/`WikiTree`（查询纯函数）、`PendingProposalStore`（建议归位 JSONL）、`URLFixup`/`DirectoryFingerprint`/`WikiExporter`（工具/一次性导出）
- `Curator/Capture/`（Service）：`CapturePayload`（契约 C2 载荷形状）、`CaptureTypeInference`（类型启发式）、`MetadataFetcher`（唯一出网点：通用/GitHub/B 站三分支）、`ArticleExtractor`（离屏 WKWebView 提取）、`BilibiliVideoLink`（B 站链接纯函数）、`FrontmostSource`（AX/AppleScript 读前台浏览器）
- `Curator/CaptureChannels/`（Controller/Middleware）：`CaptureServer`（回环 HTTP 引擎+编排）、`MultipartParser`（流式收体状态机）、`ChannelDirectoryStore`（channel.json）、`ImageStore`（图片库+缩略图，遗留画廊路径仍在用）
- `Curator/RemoteRead/`（Controller/Service，v0.2.0 新增六文件）：`RemoteReadServer`（MainActor 编排：生命周期/路由分发/五端点读 WikiLibrary）、`RemoteReadEngine`（NWListener GET-only 引擎 + `TailnetInterface` 100.64.0.0/10 发现）、`RemoteReadRouter`（路由纯函数：路径分派/参数钳制/目录安全化）、`RemoteReadModels`（DTO 与分页纯函数，JSON 形状唯一事实源）、`RemoteReadTokenStore`（token 生成/0600 落盘/吊销）、`RemoteReadPairing`（QR 载荷 + CIQRCodeGenerator）
- `Curator/MCP/`（Controller/Service）：`WikiMCPServer`（JSON-RPC 双代际）、`WikiMCPTools`/`WikiMCPToolDefinitions`（10 工具实现与 schema）、`WikiMCPForwarder`（stdio→HTTP 转发）、`AgentManual`（about 手册）
- `Curator/Views/` + `Curator/Views/Wiki/`（Static/UI）：三栏场景、列表/网格/卡片、详情、markdown 渲染（WKWebView）、快捷收录面板/中心、toast、原文查看器、B 站播放器、待确认清单、设置（`SettingsView`/`SettingsPanes` 五分类：外观/资料库/收录/MCP/远程只读）
- `Curator/Models/`（Model，旧代 SwiftData 时代为主）：`LibraryItem`/`ItemDraft`/`ItemChange`/`LibraryItemValidation`（@Model 持久实体）、`Project`/`ProjectEntry`/`ProjectStatus`/`Source`/`UserMark`（三手册时代）、`URLNormalizer`（新旧共用归一）
- `Curator/Stores/`（旧代 Repository）：`ItemStore`（SwiftData 统一资料库）、`UserStateStore`（ProjectState）、`LibraryStore`（三手册只读镜像）、`DirectoryWatcher`（VFS 监听）
- `Curator/Ports/`：`LibraryCorePort.swift`（契约 C1 端口聚合，旧代）
- `Curator/Migration/`（Migration）：检测即迁编排器 + 差异清单 + 旧库读取（一次性）
- `Curator/Parsing/`：`DailyReportParser`（三手册日报两遍式解析，旧代）
- `Curator/Support/`（Utility）：`LogoStore`（favicon 缓存）、`PreviewImageResolver`（预览图源解析 actor）、`PulseLog`（错误留痕）
- `Curator/Hotkey/`：`GlobalHotkeyCenter`（Carbon 热键 + 偏好）
- `Curator/Theme/`：`Design.swift`（设计令牌单一来源：颜色/字阶/间距/圆角/密度）
- `Curator/Resources/`：`extractor-bundle.js`（生成产物，提交进仓）
- `Curator/Resources`/`Assets.xcassets`/`AppIcon.icns`/`Info.plist`（经 project.yml properties）/`Curator.entitlements`

## android/ 包结构（v0.2.0 新增，Kotlin/Compose）
```
android/
├── settings.gradle.kts / build.gradle.kts（插件版本声明：AGP 8.13.0、Kotlin 2.2.20 ×3）
├── gradle.properties / gradle wrapper（8.14.3）
└── app/
    └── src/main/java/dev/curator/reader/
        ├── MainActivity.kt（唯一入口 Activity：WindowSizeClass 计算 + edge-to-edge 恒深色）
        ├── ReaderApplication.kt（Application：ConnectionStore 单例）
        ├── data/（数据面）
        │   ├── ConnectionPayload.kt（QR 载荷 {v,host,port,token} 容错解析）
        │   ├── ConnectionStore.kt（DataStore Preferences 三键持久化）
        │   ├── Dto.kt（@Serializable DTO，与服务端 RemoteReadModels 逐字段同名）
        │   ├── ReadApi.kt（Retrofit 五端点接口）
        │   └── LibraryRepository.kt（仓库：异常折叠成 LibraryError 四类 + ApiFactory（token 拦截器）+ Pagination 游标纯函数）
        └── ui/（Compose 界面）
            ├── AppRoot.kt（ReaderApp：无连接→连接屏；WindowSizeClass 分流手机 NavHost/pad 双栏）
            ├── AppViewModel.kt（全局状态唯一事实源：连接/树/列表分页/详情/搜索）
            ├── common/（ReaderUi.kt 标准件 / ItemRow.kt 行卡片 / ErrorPane.kt 错误态）
            ├── connect/ConnectScreen.kt（扫码主路 + 手动粘贴回退）
            ├── library/LibraryScreen.kt（目录树抽屉 + 分页列表滚动加载）
            ├── detail/DetailScreen.kt + WebViews.kt（元数据/正文/B 站 iframe/原文切换）
            ├── search/SearchScreen.kt（搜索屏，滚动加载下一页）
            └── theme/Theme.kt（Grok 风深色令牌：C 调色板 + Typography）
    └── src/test/java/dev/curator/reader/（4 类 21 用例）+ resources/（4 JSON fixture）
```
- manifest：INTERNET + CAMERA 两权限；`usesCleartextTraffic=true`（明文 http 仅指 100.x 私网段）；无离线副本、零写路径。

## 代码模式（team.md Code Style 在代码里的兑现）
- **Swift 6.0 默认 MainActor + 纯层 nonisolated**：状态对象 `@Observable @MainActor final class`（WikiLibrary/WikiCaptureService/CaptureServer/RemoteReadServer/GlobalHotkeyCenter/ToastCenter/QuickCaptureCenter），经 `.environment()` 注入视图；纯函数集中 `nonisolated enum` 命名空间 + static（WikiQuery/BilibiliVideoLink/HeadMetadataParser/CaptureTypeInference/URLNormalizer/FrontmostLogic/ArticleExtractorLogic/WikiID/WikiSlug/MarkdownHTML/RemoteReadRouter/RemoteReadModels/TailnetInterface/RemoteReadToken/RemoteReadPairing）。
- **队列封闭并发**：`CaptureServerEngine`/`Connection`/`MultipartParser`、`RemoteReadEngine`/`RemoteReadConnection` 用 `@unchecked Sendable` + 自有串行队列；跨隔离域单值传递用 `final class Box`（semaphore happens-before 注释成文）。
- **协议端口 + 注入**：编排只依赖 `WikiCaptureSubmitting`/`MetadataFetching`/`ArticleExtracting`/`ImageStoring`/`CaptureLogging` 形状，测试注入桩；扩展进程组合根在 `ShareSubmission` 生产接缝；RemoteRead 的 `hostProvider`/`portProvider` 注入位让测试绑 127.0.0.1 保持封闭。
- **中文注释密度高且带依据编号**：注释普遍引用 FR/BR/AC/NFR/ADR/契约编号（如 BR3.4/NFR7.7/契约 C2/FR1.4）。
- **安全纪律**：写盘一律原子（同卷 tmp+rename）；路径安全化拒绝绝对路径与 `..`（含 /api/v1/ 的 dir 参数）；扩展名白名单；恒定时间 token 比较；HTTP 响应同构 401 防探测；CSP 禁脚本的 WebView 渲染；token 文件 0600。
- **降级不阻断**：通道 degraded、远程只读 degraded（无 Tailscale 接口）、favicon 缺席、正文提取失败、缩略图失败全部静默降级 + Pulse 留痕（NFR5 主线）。
- **共源 membership**（project.yml）：`ShareSubmission`/`ShareFailureReason` 编进主 target（单测直测扩展进程逻辑）；Capture 纯函数 6 文件编进扩展 target（类型预览共源）。
- **Kotlin 侧**：`@Serializable data class` DTO 与服务端逐字段同名（契约面靠 DtoTest fixture 防漂移）；sealed class/interface 表状态（LibraryError/TreeState/ListState/DetailState）；Compose 单 Activity + ViewModel 持 mutableStateOf；token 经 OkHttp 拦截器统一注入不散落。

## extractor 包结构
- `content/extractor.ts` — 唯一规格源：Readability 打分（深 clone 防改写活页）、turndown 转 markdown（`_` 不转义、微信 data-src 懒图规则、列表标记单空格）、64 字下限、3s 提取守卫
- `app-extractor-entry.ts` — 同步入口 shim：`window.__curatorExtractArticle()` 返回 JSON 串或 null（evaluateJavaScript 桥不了 Promise）
- `tests/extractor.test.ts` — jsdom + 静态 HTML fixture 直测提取
