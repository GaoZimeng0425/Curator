# Developer Code Scan — Curator（intent: 261122-android-viewer）

> 快照口径：head_commit `b7aafaf5d1c139fe928e571509bd1fb885a2bad8`，snapshot paths `["./"]`。
> 工作区现状：HEAD 之上有**未提交改动**（2026-11-22 当天的「扩展壳退役 + extractor 化」改造）——
> `extension/`（WXT 浏览器扩展）整目录已删、`extractor/` npm 包为新增未跟踪目录、
> `ExtensionPairingModel.swift`/`PairTokenStore.swift` 已删、`ArticleExtractor.swift`/
> `FrontmostSource.swift`/`OriginalPageView.swift`/`ToastCenter.swift`/`Curator/Resources/`
> 为新增。本扫描按磁盘现状记录（fingerprint 亦按磁盘态计），凡与 brief 描述不符处以本文件为准。

## Developer Code Scan Results

### Scan Coverage
- **Analyzed deeply**:
  - `project.yml`（XcodeGen 唯一事实来源：三 target、SPM 依赖、entitlements、共源 membership）
  - `build.sh`（发布流水线：门 C/D/A/A′/A″ → archive → 真签名 → DMG → 安装 → 冒烟）
  - `Curator/App/`（CuratorApp 组合根 + AppModel）
  - `Curator/CaptureChannels/`（CaptureServer / ChannelDirectoryStore / MultipartParser / ImageStore）
  - `Curator/Capture/`（CapturePayload / CaptureTypeInference / MetadataFetcher / ArticleExtractor / BilibiliVideoLink / FrontmostSource）
  - `Curator/MCP/`（WikiMCPServer / WikiMCPTools / WikiMCPToolDefinitions / WikiMCPForwarder / AgentManual）
  - `Curator/Wiki/`（WikiLibrary / WikiItem / FileStore / FrontmatterCodec / WikiQuery / WikiTree / PendingProposalStore / URLFixup / DirectoryFingerprint / WikiExporter）
  - `Curator/Models/`（LibraryItem / Project / ProjectEntry / ProjectStatus / Source / URLNormalizer / UserMark）
  - `Curator/Ports/LibraryCorePort.swift`、`Curator/Stores/`（ItemStore / LibraryStore / UserStateStore / DirectoryWatcher）
  - `Curator/Support/`（LogoStore / PreviewImageResolver / PulseLog）、`Curator/Hotkey/GlobalHotkeyCenter.swift`
  - `Curator/Migration/MigrationRunner.swift`（其余迁移文件读头部分类）
  - `Curator/Views/Wiki/WikiSceneView.swift`、`Curator/Views/SettingsView.swift`、`Curator/Views/SettingsPanes.swift`
  - `ShareExtension/`（ShareSubmission / ShareViewController / ShareFailureReason + entitlements）
  - `extractor/`（package.json / tsconfig / vitest.config / content/extractor.ts / app-extractor-entry.ts / tests 头部）
  - `scripts/build-extractor.sh`
  - 根配置：`.gitignore` / `.swiftlint.yml` / `.swiftformat` / `DESIGN.md` / `AGENT-FLOW-SKELETON.md` / `.mcp.json`（工具配置）/ 双 target entitlements / `Curator/Info.plist`（经 project.yml properties）
- **Skimmed only**:
  - `Curator/Views/Wiki/` 其余视图（WikiDetailView / WikiListView / WikiSidebarView / WikiGridView / WikiGridCard / MarkdownHTML（前 100 行深读，含 CSP 要点）/ MarkdownBodyView / QuickCapture 三件 / OriginalPageView / ToastCenter / PendingConfirmSheet / VideoPlaybackArea / BilibiliPlayerView / SiteLogoView / WikiDropSupport / ItemActionsToolbar / CuratorMark / DurationBadge / LinkOpener）——读文件头注释与结构定职责，未逐行读实现
  - `Curator/Theme/Design.swift`（702 行设计令牌，读头部确认单一来源性质）
  - `Curator/Parsing/DailyReportParser.swift`（前 80 行：两遍式日报解析）
  - `Curator/Migration/` 其余文件（MigrationState / MigrationReport / ItemDraftSource / LegacyReportSource / LegacyStoreReader / MigrationFirstRunCardState 头部）
  - `CuratorTests/`（38 文件按文件名与用例计数盘点：共 319 个 `func test`）、`CuratorUITests/`（2 文件 6 用例）、`CuratorTests/Fixtures/`（5 份日报 fixture 文件名）
  - `extractor/tests/extractor.test.ts`（头部 + 用例计数 9 个 `it`）
  - `design/`（设计过程文档目录，非代码）
- **Left out**:
  - `.build/`、`build/`、`.dd/`（构建产物/本地 DerivedData，`.gitignore` 忽略）
  - `.archify/`、`.zcode/`、`.claude/`、`aidlc/`、`.aidlc-engine/`、`extractor/aidlc`（AI-DLC 工作区与工具态）
  - `extractor/node_modules/`、`extractor/coverage/`（依赖与覆盖率产物）
  - `Curator.xcodeproj/`（XcodeGen 生成物，project.yml 是唯一事实来源；project 规则禁直接编辑）
  - `Curator/Resources/extractor-bundle.js`（`scripts/build-extractor.sh` 的生成产物，提交进仓但由源 `extractor/content/extractor.ts` 派生）
  - `Curator/Assets.xcassets`、`Curator/AppIcon.icns`（二进制资源）
  - `default.profraw`（未跟踪的覆盖率副产物）

### Packages Found
- Curator — macOS 应用主 target — Swift 6.0 — 三栏 Wiki 资料库 + 收录通道 + MCP 服务
- ShareExtension — app-extension target — Swift 6.0 — 分享菜单收录（沙盒进程，回环 POST /capture）
- CuratorTests — 单元测试 target — Swift/XCTest — 319 用例（宿主 = 主应用）
- CuratorUITests — UI 测试 target — Swift/XCUI — 6 用例（a11y 审计/探针）
- extractor — npm 子包 — TypeScript — 共享正文提取引擎（Readability + turndown），rolldown 打 IIFE 供 App 离屏 WKWebView 注入；浏览器扩展壳已于 2026-11-22 删除（工作区未提交）

### Build System
- **Type**: XcodeGen（project.yml → Curator.xcodeproj）+ SPM（Swift 侧）+ npm（extractor 子包）+ bash 发布脚本（build.sh）
- **Config Files**: `project.yml`、`build.sh`、`scripts/build-extractor.sh`、`extractor/package.json`、`extractor/tsconfig.json`、`extractor/vitest.config.ts`、`.swiftformat`、`.swiftlint.yml`、`extractor/.prettierignore`（prettier 检查在 `extractor/` 目录内运行）
- **Build Dependencies**: Curator → ShareExtension（app-extension 嵌入 PlugIns）+ 共源（ShareSubmission/ShareFailureReason 编进主 target；Capture 纯函数 6 文件编进扩展 target）；CuratorTests → Curator（TEST_HOST）；Curator/Resources/extractor-bundle.js ← extractor（rolldown 手动构建，产物提交）

### APIs Discovered
- 回环 HTTP 通道（`Curator/CaptureChannels/CaptureServer.swift`）— 3 端点：`GET /health`（X-Curator: 1）、`POST /capture`（multipart，X-Curator: 1）、`POST /mcp`（JSON-RPC，X-Curator-Token 主 token）；只绑 127.0.0.1:43180
- MCP 工具面（`Curator/MCP/WikiMCPTools.swift`）— 10 工具：search / tree / list_inbox / get / create / update / move / propose_move / about / delete（stdio `Curator --mcp` 转发 → POST /mcp）
- 扩展回环协议（`ShareExtension/ShareSubmission.swift`）— channel.json 现读 {port, token, pid} → 单次 POST multipart（payload JSON 部件 + 可选 image 二进制部件）
- 内部 Swift 协议面 — `WikiCaptureSubmitting`、`MetadataFetching`、`ArticleExtracting`、`ImageStoring`/`ImageReading`、`ItemStoring`/`UserMarking`（LibraryCorePort，旧代）、`CaptureLogging`/`ItemStoreLogging`、`PreviewPageFetching`
- JS 注入面 — `window.__curatorExtractArticle()`（extractor-bundle.js，同步返回 JSON 串或 null）；WKScriptMessageHandler `curatorBodyHeight`（正文量高）

### Frameworks & Libraries
- SwiftUI + AppKit（NSPanel 非激活浮层、NSEvent monitor、NSOpenPanel）— 系统框架 — UI
- Network.framework（NWListener/NWConnection）— 系统框架 — 回环 HTTP 服务（手写 HTTP/1.1 帧）
- WebKit（WKWebView ×4 家族：正文池 JS 关 / 离屏提取器 / B 站播放器 / 原文查看器）— 系统框架 — 渲染与提取
- SwiftData — 系统框架 — 仅旧代遗留（迁移源 + 一次性导出源）
- Carbon HIToolbox — 系统框架 — 全局热键 RegisterEventHotKey
- CryptoKit — 系统框架 — WikiID（SHA256）、TokenComparison
- Kingfisher — SPM `from: 8.0.0`（team 在案解析版 8.13.0）— 图片下载与缓存
- Pulse / PulseUI — SPM `from: 1.0.0`（在案 1.1.0）— 本地错误留痕（零网络）
- swift-cmark（cmark-gfm / cmark-gfm-extensions）— SPM `from: 0.9.0` — GitHub 同款 Markdown→HTML
- @mozilla/readability ^0.6.0 + turndown ^7.2.5 — npm — 正文提取（extractor 包，唯一生产依赖）
- typescript ^5.9.2 / vitest ^5.0.5 / rolldown ^1.2.16 / prettier ^3.9.10 / jsdom ^30 — npm dev — extractor 检查/测试/打包

### Test Coverage
- **Test Directories**: `CuratorTests/`（38 文件 319 用例 + Fixtures/ 5 份日报样本）、`CuratorUITests/`（2 文件 6 用例）、`extractor/tests/`（1 文件 9 `it`）
- **Test Frameworks**: XCTest（单测经 TEST_HOST 宿主主应用）、XCUI（UI/audit）、Vitest + jsdom（extractor）
- **Coverage Config**: vitest v8 provider、`include: ["content/**"]`、`thresholds: { lines: 80 }`（`extractor/vitest.config.ts`）；Swift 侧 build.sh 门 A 带 `-enableCodeCoverage YES`（无阈值门，覆盖率数字进 xcresult）

### Code Quality Indicators
- **Linting**: SwiftFormat（`.swiftformat`，swift 6.0 / indent 4）+ SwiftLint（`.swiftlint.yml`，included 白名单三目录，存量校准：line_length 160/280、type_body_length error 400）；extractor 用 prettier（build.sh 门 C 在 extractor/ 内跑 `npx prettier --check .`）
- **CI/CD**: 无远端 CI；本地发布流水线 `build.sh` 内联五门（C 格式 / D 静态 / A 全量单测 / A′ tsc / A″ vitest+coverage）+ archive/签名/DMG/安装/冒烟，`--skip-gates` 仅限冒烟调试
- **Documentation**: 根 `DESIGN.md`（v6 设计规范，头部标注已被 requirements v7 吸收）、`AGENT-FLOW-SKELETON.md`（开发流程骨架）；源码中文注释密度极高且带需求编号（FR/BR/AC/NFR/ADR 引用）；无 README

### Technical Debt Signals
- SwiftData 旧代核心整套并存：`ItemStore`/`UserStateStore`/`LibraryStore`/`AppModel`/`Models/Project*`/`DailyReportParser`/`Migration/*`/`WikiExporter`——仅服务一次性迁移与 `--curator-export-wiki`，正常运行路径不触碰但仍编进主 target
- 工作区未提交的大改（extension/ 删除 + extractor 化）：`project.yml`/`build.sh` 已切到新门（A′/A″ extractor），但 git 状态里 `.swiftlint.yml`、多处源文件仍在修改态——提交前需一轮全量 build.sh 收口
- `Curator.xcodeproj` 与生成产物 `extractor-bundle.js` 提交进仓（后者注释明确「改 extractor.ts 后手动重跑脚本同步」——存在忘同步风险）
- `type_body_length error 400`、`force_try` 降 warning 等存量迁就配置（有意为之，非腐化）
- `LibraryStore.defaultRootPath` 硬编码 `~/Documents/Learn/macos`（旧代三手册遗留）

## Handoff Summary
- **Intent-relevant finding**: Android 只读预览端要「经 Tailscale 在线直连 Curator 只读 API」，但现状没有任何可直接复用的网络读面：(1) `CaptureServerEngine.bind` 用 `NWParameters.requiredLocalEndpoint` **内核级只绑 127.0.0.1**（`CaptureServer.swift:146-149`），Tailscale 接口上不可达；(2) `isLocalHostHeader` 只认 `127.0.0.1[:43180]`（`CaptureServer.swift:242-245`），远端客户端即使连通也会被 401 拒；(3) 现有读能力只在 MCP 工具面（search/tree/list_inbox/get），走 `POST /mcp` + 主 token（channel.json 内、0600、随启动轮换），对移动端是重量级 JSON-RPC 而非只读 REST；(4) `/health` 与 `/capture` 是收录面不是读面。读模型的天然事实源是 `WikiItem` frontmatter 契约（`FrontmatterCodec`，键序钉死）与 `WikiQuery`（scope + 多词 AND 加权搜索 + timeBands）纯函数——两者是设计 Android 读 API 时最直接的语义基准。
- **Risks / follow-up**: 上述四点意味着 Android 端需要**新增**一个绑定 Tailscale 接口（或经代理）的只读端点面，且需处理准入模型（现有通道头/Host 校验/token 三层都按回环设计）；token 每次启动轮换（`CaptureToken.generate`，`CaptureServer.swift:21-29`），移动端凭据分发需要独立方案；工作区未提交的 extractor 化改造需先落定（build.sh 全绿）再做叠加设计；ShareExtension 共源 membership 与 App Group 镜像逻辑（`ChannelDirectoryStore`，主端点在 `~/Library/Application Support/Curator/channel.json`，App Group 仅尽力镜像）是跨进程契约的既有先例。
