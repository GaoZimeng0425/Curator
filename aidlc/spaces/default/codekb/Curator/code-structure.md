# Code Structure — Curator

## 包/模块组织（仓库根）
- `Curator/` — 主应用 target（SwiftUI，按功能域分目录，feature-first）
- `ShareExtension/` — 分享扩展 target（3 个源文件 + entitlements + Info.plist）
- `CuratorTests/` — 单元测试 target（38 文件 + `Fixtures/` 日报样本）
- `CuratorUITests/` — UI/audit 测试 target（2 文件）
- `extractor/` — npm 子包（TypeScript 提取引擎；`content/extractor.ts` 规格 + `app-extractor-entry.ts` App 入口 shim + `tests/`）
- `scripts/build-extractor.sh` — extractor → `Curator/Resources/extractor-bundle.js` 打包脚本
- `project.yml` / `build.sh` / `.swiftformat` / `.swiftlint.yml` / `DESIGN.md` / `AGENT-FLOW-SKELETON.md` — 构建与规范根文件
- `design/` — 设计过程文档（线稿/规范/评审，非代码）
- 已删（工作区未提交）：`extension/`（WXT 浏览器扩展整目录）

## 主应用目录与文件分类
- `Curator/App/`（Configuration）：`CuratorApp.swift`（组合根：装配 WikiLibrary/WikiCaptureService/CaptureServer/MCP/热键/面板，处理 `--mcp`/`--curator-*` 启动参数）、`AppModel.swift`（旧代 UI 纯状态，遗留）
- `Curator/Wiki/`（Model/Repository，核心域）：`WikiLibrary`（运行时投影）、`WikiItem`/`WikiID`/`WikiSlug`（值类型与 id 推导）、`FileStore`（唯一写盘面）、`FrontmatterCodec`（YAML 子集编解码）、`WikiQuery`/`WikiTree`（查询纯函数）、`PendingProposalStore`（建议归位 JSONL）、`URLFixup`/`DirectoryFingerprint`/`WikiExporter`（工具/一次性导出）
- `Curator/Capture/`（Service）：`CapturePayload`（契约 C2 载荷形状）、`CaptureTypeInference`（类型启发式）、`MetadataFetcher`（唯一出网点：通用/GitHub/B 站三分支）、`ArticleExtractor`（离屏 WKWebView 提取）、`BilibiliVideoLink`（B 站链接纯函数）、`FrontmostSource`（AX/AppleScript 读前台浏览器）
- `Curator/CaptureChannels/`（Controller/Middleware）：`CaptureServer`（回环 HTTP 引擎+编排）、`MultipartParser`（流式收体状态机）、`ChannelDirectoryStore`（channel.json）、`ImageStore`（图片库+缩略图，遗留画廊路径仍在用）
- `Curator/MCP/`（Controller/Service）：`WikiMCPServer`（JSON-RPC 双代际）、`WikiMCPTools`/`WikiMCPToolDefinitions`（10 工具实现与 schema）、`WikiMCPForwarder`（stdio→HTTP 转发）、`AgentManual`（about 手册）
- `Curator/Views/` + `Curator/Views/Wiki/`（Static/UI）：三栏场景、列表/网格/卡片、详情、markdown 渲染（WKWebView）、快捷收录面板/中心、toast、原文查看器、B 站播放器、待确认清单、设置（`SettingsView`/`SettingsPanes` 四分类）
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

## 代码模式（team.md Code Style 在代码里的兑现）
- **Swift 6.0 默认 MainActor + 纯层 nonisolated**：状态对象 `@Observable @MainActor final class`（WikiLibrary/WikiCaptureService/CaptureServer/GlobalHotkeyCenter/ToastCenter/QuickCaptureCenter），经 `.environment()` 注入视图；纯函数集中 `nonisolated enum` 命名空间 + static（WikiQuery/BilibiliVideoLink/HeadMetadataParser/CaptureTypeInference/URLNormalizer/FrontmostLogic/ArticleExtractorLogic/WikiID/WikiSlug/MarkdownHTML）。
- **队列封闭并发**：`CaptureServerEngine`/`Connection`/`MultipartParser` 用 `@unchecked Sendable` + 自有串行队列；跨隔离域单值传递用 `final class Box`（semaphore happens-before 注释成文）。
- **协议端口 + 注入**：编排只依赖 `WikiCaptureSubmitting`/`MetadataFetching`/`ArticleExtracting`/`ImageStoring`/`CaptureLogging` 形状，测试注入桩；扩展进程组合根在 `ShareSubmission` 生产接缝。
- **中文注释密度高且带依据编号**：注释普遍引用 FR/BR/AC/NFR/ADR/契约编号（如 BR3.4/NFR7.7/契约 C2）。
- **安全纪律**：写盘一律原子（同卷 tmp+rename）；路径安全化拒绝绝对路径与 `..`；扩展名白名单；恒定时间 token 比较；HTTP 响应同构 401 防探测；CSP 禁脚本的 WebView 渲染。
- **降级不阻断**：通道 degraded、favicon 缺席、正文提取失败、缩略图失败全部静默降级 + Pulse 留痕（NFR5 主线）。
- **共源 membership**（project.yml）：`ShareSubmission`/`ShareFailureReason` 编进主 target（单测直测扩展进程逻辑）；Capture 纯函数 6 文件编进扩展 target（类型预览共源）。

## extractor 包结构
- `content/extractor.ts` — 唯一规格源：Readability 打分（深 clone 防改写活页）、turndown 转 markdown（`_` 不转义、微信 data-src 懒图规则、列表标记单空格）、64 字下限、3s 提取守卫
- `app-extractor-entry.ts` — 同步入口 shim：`window.__curatorExtractArticle()` 返回 JSON 串或 null（evaluateJavaScript 桥不了 Promise）
- `tests/extractor.test.ts` — jsdom + 静态 HTML fixture 直测提取
