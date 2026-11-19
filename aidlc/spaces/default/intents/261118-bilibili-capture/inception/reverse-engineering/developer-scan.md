# Developer Code Scan — Curator（全量重扫）

## Developer Code Scan Results

- 日期：2026-11-18；commit `d61cc06573b0844b6c6662d94bfb4eae9a2d2495`（main）。
- 口径：既有 CodeKB 描述的 SwiftData/LibraryStore 旧架构已废弃，本次为全量重扫（kind: full），不参考旧库。

### Scan Coverage
- **Analyzed deeply**:
  - `./`（全仓库一手源码整体读透，下列为主要目录）
  - Curator/App/（CuratorApp 组合根、AppModel、MainWindowPresenter）
  - Curator/Wiki/（FileStore、FrontmatterCodec、WikiItem、WikiLibrary、WikiCaptureService、WikiQuery、WikiTree、WikiExporter、PendingProposalStore、DirectoryFingerprint、URLFixup）
  - Curator/MCP/（WikiMCPServer、WikiMCPTools、WikiMCPToolDefinitions、WikiMCPForwarder、AgentManual）
  - Curator/CaptureChannels/（CaptureServer、ChannelDirectoryStore、MultipartParser、PairTokenStore、ImageStore、ExtensionPairingModel）
  - Curator/Capture/（MetadataFetcher、CapturePayload、CaptureTypeInference）
  - Curator/Models/、Curator/Ports/、Curator/Stores/、Curator/Parsing/、Curator/Migration/（旧 SwiftData 架构与迁移层）
  - Curator/Hotkey/、Curator/Support/（PreviewImageResolver、LogoStore、PulseLog）、Curator/Theme/Design.swift
  - Curator/Views/ 与 Curator/Views/Wiki/（全部 18 个视图文件，大文件头 80–120 行精读 + 关键实现段）
  - ShareExtension/（ShareViewController、ShareSubmission、ShareFailureReason）
  - extension/（package.json、wxt.config.ts、core/ 4 文件全文、content/extractor.ts、entrypoints/background.ts 头部；coverage/ 为生成物跳过）
  - CuratorTests/（30 个测试文件的套件形态与函数计数）、CuratorTests/Fixtures/、CuratorUITests/
  - project.yml、build.sh、.swiftlint.yml、.swiftformat、.mcp.json、.gitignore、AGENTS.md、DESIGN.md、AGENT-FLOW-SKELETON.md
  - design/（目录粒度浏览：redesign-20261102、ui-directions-20261105、requirements、hallmark——设计过程档案，非源码）
- **Skimmed only**:
  - Curator/Theme/Design.swift 中段数值令牌（结构已明，逐项数值不逐行核对）
  - Curator/Views/Wiki/WikiListView.swift 与 WikiDetailView.swift 的 400 行以后纯布局段
  - Curator/Parsing/DailyReportParser.swift 的正则实现细节（旧架构，只确认形态与归属）
  - extension/entrypoints/popup/main.ts、options/main.ts（UI 胶水，core 逻辑已全读）
- **Left out**:
  - .git/、.build/（本地构建产物与 xcresult）、build/（DerivedData）、.dd/（SPM 缓存）
  - .claude/、.kiro/、.codex/、.cursor/、.opencode/、aidlc/、.aidlc-engine/、.zcode/、.archify/（AI-DLC 自身与本地工具状态）
  - extension/node_modules/、extension/.output/、extension/.wxt/、extension/coverage/（依赖与生成物）
  - Curator.xcodeproj/（XcodeGen 生成物，源头是 project.yml）

### Packages Found
- Curator — application — Swift 6 / SwiftUI — macOS 主应用（文件树 Wiki 资料库 + MCP 服务 + 回环 HTTP 通道）
- ShareExtension — app-extension — Swift — 系统分享菜单入口（沙盒，回环 POST 提交）
- CuratorTests — bundle.unit-test — Swift/XCTest — 单元测试（TEST_HOST 挂主应用）
- CuratorUITests — bundle.ui-test — Swift/XCTest — 可访问性 audit 走查
- curator-extension — browser extension — TypeScript（WXT, MV3）— 浏览器一键收录（popup/右键菜单/正文提取/配对）

### Build System
- **Type**: XcodeGen 生成 Xcode 工程 + SPM 远程依赖 + npm（extension 子包）
- **Config Files**: project.yml（targets/schemes/entitlements 全量声明）、build.sh（本地发布流水线）、.swiftlint.yml、.swiftformat、extension/{package.json,wxt.config.ts,tsconfig.json,vitest.config.ts,eslint.config.mjs,.prettierrc}、.mcp.json（开发期 MCP 服务，非产品）
- **Build Dependencies**: Curator → ShareExtension（嵌入 PlugIns）；Curator → Kingfisher/Pulse(Pulse+PulseUI)/swift-cmark(cmark-gfm+cmark-gfm-extensions)；CuratorTests → Curator；ShareExtension 共源编入 7 个主应用文件（CaptureTypeInference、CapturePayload、LibraryItem、UserMark、ProjectStatus、URLNormalizer、ChannelDirectoryStore）+ ShareSubmission/ShareFailureReason 反向编入主应用 target 供单测
- **关键构建设置**: macOS 15.0 部署目标、SWIFT_VERSION 6.0、SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor、SWIFT_APPROACHABLE_CONCURRENCY=YES、CODE_SIGNING_ALLOWED=NO（Xcode 27 App Group entitlement 需 profile 的绕行；发布时 build.sh ③ 用 octok-dev 手签补回）

### APIs Discovered
- MCP 工具面 — Curator/MCP/WikiMCPTools.swift — 10 个工具（search/tree/list_inbox/get/create/update/move/propose_move/about/delete；brief 中「8 个」为旧口径，现网实为 10）
- 本地 HTTP 通道 — Curator/CaptureChannels/CaptureServer.swift — 3 端点（GET /health、POST /capture、POST /mcp；127.0.0.1 随机端口，X-Curator-Token 双凭据鉴权）
- Swift 内部协议面 — WikiCaptureSubmitting / MetadataFetching / CaptureLogging / ItemStoreLogging / PreviewPageFetching / LinkOpening / ImageStoring / ImageReading / ItemStoring / UserMarking / LegacyStateSourcing / ItemDraftSourcing
- 启动参数面 — CuratorApp.handleLaunchArguments — --mcp / --curator-dump-stats / --curator-autoquit / --curator-open-capture / --curator-export-wiki [--curator-wiki-root=]

### Frameworks & Libraries
- Kingfisher 8.13.0（project.yml from 8.0.0）— 网格卡片图片下载/缩图/内存+磁盘缓存（KFImage）
- Pulse 1.1.0 — 本地结构化错误留痕（LoggerStore.storeMessage，零网络）
- swift-cmark 0.9.0 — GitHub 同款 cmark-gfm 渲染 markdown→HTML 交 WKWebView
- swift-log 1.16.2 — Pulse 传递依赖
- @mozilla/readability ^0.6.0 — 扩展正文提取
- wxt ^0.21.5 / vitest ^5.0.5 / typescript ^5.9.2 / eslint ^9.39.0 / prettier ^3.9.10 — 扩展构建与质量链

### Test Coverage
- **Test Directories**: CuratorTests/（30 文件、251 个 test 函数、5 个 md fixture）、CuratorUITests/（2 文件 6 用例）、extension/tests/（5 文件 49 用例）
- **Test Frameworks**: XCTest（单测 + XCUI）、Vitest（扩展）
- **Coverage Config**: build.sh 门 A 开 -enableCodeCoverage YES（xcresult 留档）；extension vitest @vitest/coverage-v8；无最低覆盖率阈值脚本

### Code Quality Indicators
- **Linting**: .swiftlint.yml（included 白名单三目录；trailing_comma 整条关闭；force_try 降 warning；line_length 160/280）+ .swiftformat（swiftversion 6.0、indent 4、stripunusedargs closure-only）+ extension eslint/prettier
- **CI/CD**: 无远端 CI；build.sh 本地双栈门（swiftformat/prettier/swiftlint/eslint/xcodebuild test/wxt+tsc/vitest）→ archive → codesign → DMG keep-last → /Applications → 冒烟自检 → 重启
- **Documentation**: AGENTS.md（工作规则）、DESIGN.md（设计规范 v6+滚动条硬规则）、AGENT-FLOW-SKELETON.md（开发流程门）、代码内中文「为什么」注释密度极高（几乎每个非平凡决策都有依据引用 BR/NFR/ADR 编号）

### Technical Debt Signals
- 旧 SwiftData 架构代码全量在仓（Stores/ItemStore、LibraryStore、UserStateStore、Models/LibraryItem、Parsing/DailyReportParser、Ports/、Migration/ 共 ~3.2k 行）：现役消费点只剩 `--curator-export-wiki` 一次性导出（WikiExporter→ItemStore）与 ShareExtension 共源的 LibraryItem 类型；死代码面大
- Curator/App/AppModel.swift（142 行，LibrarySection/LibraryQuery/AppModel）无任何引用点——纯死代码（grep 全仓零调用）
- WikiSceneView 头注释仍写「外部存储变更通过 2s 轮询拉齐」，与实现矛盾（2026-11-14 用户裁决后已无任何 Timer/轮询；refresh 只在首帧/重试/--curator-dump-stats/MCP 首请求触发）——文档漂移
- try! ×5（ProjectEntry/DailyReportParser 的 NSRegularExpression 静态编译期正则，fixture 契约保证合法——swiftlint 已降级为 warning 的既知存量）
- swiftlint:disable:next ×3（optional_data_string_conversion，均为 lossy 解码的既知用法）
- CODE_SIGNING_ALLOWED=NO 的签名绕行依赖 build.sh 手签，属环境性技术债（注释在案）

## Handoff Summary
- **Intent-relevant finding**: bilibili 收录链路已全线就位：`CaptureTypeInference.videoLinkHosts`（Curator/Capture/CaptureTypeInference.swift:10-16）含 `bilibili.com` 与 `b23.tv`（本域或任意子域命中即 .videoLink）；MCP `create` 与 HTTP `/capture`（扩展/分享）共用 `WikiCaptureService.submit` → `MetadataFetcher.fetch`（通用 HTML head 提取 og:title/og:description/og:image 声明级解析，无 DOM）→ `_inbox` 落盘；封面 `cover` 字段（frontmatter）已由 MCP create/update 可写（commit 7bc6f32），网格卡片图源优先级 image > cover > 页面 og:image（PreviewSource.forItem，Curator/Support/PreviewImageResolver.swift:22-31）。bilibili 页面的 og:image 指向 hdslb.com CDN，现有 PreviewImageResolver+Kingfisher 链路可直接消费 http(s) 图片地址，无需新通道。
- **Risks / follow-up**:
  1. MetadataFetcher 的 og:description 抓取对视频站可能拿到频道/UP 主描述而非视频摘要（head 区声明级提取的既知边界）；B 站页面为 SSR，og:title/og:image 可用，但分 P/番剧页的 canonical 归并未验证。
  2. MCP 工具实为 10 个而非 brief 所写 8 个（about/propose_move 为后增）——api-documentation.md 已按实网 10 个记录，后续阶段引用时以此为准。
  3. WikiSceneView 头注释的「2s 轮询」为陈旧描述，外部（agent 直接改文件）变更在 2026-11-14 裁决后不再被监听——一切写入必须经应用内 WikiLibrary/MCP/HTTP 通道，否则界面不可见。
  4. 旧 SwiftData 层与 AppModel 死代码在仓，任何「复用 ItemStore」的提议都应指向 WikiLibrary/FileStore。
