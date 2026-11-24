# Developer Code Scan — 261122-android-share-capture

- 扫描日期：2026-11-22
- head_commit：ad1250f067fee61b1876293aaa56f33218a3d527（tag v0.2.0，build 39）
- 扫描口径：全量重扫（整体替换）。上一轮 CodeKB（2026-11-22 上午，b7aafaf 磁盘态，随 33d3307 提交）之后源码唯一增量 = ad1250f：`Curator/RemoteRead/` 六文件、`android/` 整工程、`README.md`、`CuratorApp/SettingsPanes/SettingsView/WikiLibrary` 适配改动。其余源码与上午扫描磁盘态一致（git diff 核验），本次按上午深读结论 + 本轮抽查复核收口。
- 交接文件写定后不再改名/移动/修改。

## Developer Code Scan Results

### Scan Coverage
- **Analyzed deeply**:
  - Curator/RemoteRead/（RemoteReadServer.swift / RemoteReadEngine.swift / RemoteReadRouter.swift / RemoteReadModels.swift / RemoteReadTokenStore.swift / RemoteReadPairing.swift 六文件全文）
  - CuratorTests/RemoteReadTests.swift（16 用例全文）
  - android/ 整工程：build.gradle.kts（root + app）/ settings.gradle.kts / gradle.properties / gradle-wrapper.properties / AndroidManifest.xml / main 全部 12 个 Kotlin 文件 / test 全部 4 个 Kotlin 文件 / test resources 4 个 JSON fixture / themes.xml
  - README.md（Android Reader 使用与构建说明全文）
  - ad1250f 触碰的既有文件：Curator/App/CuratorApp.swift（远程只读装配与启动接线）、Curator/Views/SettingsPanes.swift（RemoteReadSettingsPane 全节）、Curator/Views/SettingsView.swift（第五分类 remoteRead）、Curator/Wiki/WikiLibrary.swift（imageData 只读入口）
  - 构建面：build.sh / project.yml / .swiftlint.yml / scripts/build-extractor.sh / extractor/package.json / tsconfig.json / vitest.config.ts / app-extractor-entry.ts / extractor/content/extractor.ts（头部与规则段）
  - 复核抽查：ShareExtension/ShareSubmission.swift（提交编排全文头部）、Curator/Wiki/FileStore.swift（布局与安全化头部）、Curator/CaptureChannels/CaptureServer.swift（Host 校验与绑定点精确取证）
- **Skimmed only**:
  - Curator/ 其余目录（App/Capture/CaptureChannels/MCP/Migration/Models/Parsing/Ports/Stores/Support/Theme/Views/Wiki 其余文件）——按上午扫描结论 + 文件头/关键符号抽查复核，本轮无源码变化
  - CuratorTests/ 其余 37 文件与 CuratorUITests/ 2 文件——按文件名与用例计数盘点（38 文件 / 335 `func test`；UITests 6 用例）
  - extractor/tests/extractor.test.ts（9 个 `it`，jsdom 静态 fixture 口径）
  - design/ 六个日期目录（设计过程文档，非代码）
- **Left out**:
  - build/（xcodebuild DerivedData，gitignored）
  - .build/（build.sh 工作区）
  - android/.gradle/、android/app/build/、android/build/（gradle 生成物，gitignored）
  - android/local.properties（gitignored 本地 SDK 路径）
  - extractor/node_modules/、extractor/coverage/、extractor/aidlc/（gitignored）
  - extractor/package-lock.json（锁文件，生成物）
  - Curator.xcodeproj/（XcodeGen 生成物；事实源 project.yml）
  - Curator/Resources/extractor-bundle.js（rolldown 生成产物，提交进仓）
  - aidlc/、.claude/、.zcode/（AI-DLC 工作区与配置）
  - default.profraw（coverage 残留）

### Packages Found
- Curator — macOS 主应用 — Swift 6.0（SwiftUI）— 个人藏品库：收录/整理/读面/通道/MCP/迁移
- ShareExtension — macOS 分享扩展（appex，沙盒）— Swift — 分享菜单收录提交端
- CuratorTests — 单元测试 target — Swift — TEST_HOST 宿主主应用
- CuratorUITests — UI/audit 测试 target — Swift — XCUI
- extractor — npm 子包 — TypeScript — 共享正文提取引擎（Readability + turndown）
- android（Curator Reader，applicationId dev.curator.reader）— Android 只读客户端 — Kotlin 2.2.20 + Jetpack Compose — 经 Tailscale 直连只读 API 远程浏览资料库

### Build System
- **Type**: XcodeGen（project.yml → Curator.xcodeproj）+ npm（extractor）+ Gradle 8.14.3 / AGP 8.13.0（android，wrapper 8.14.3）
- **Config Files**: project.yml、build.sh、scripts/build-extractor.sh、extractor/package.json / tsconfig.json / vitest.config.ts、android/settings.gradle.kts、android/build.gradle.kts、android/app/build.gradle.kts、android/gradle.properties、.swiftformat、.swiftlint.yml
- **Build Dependencies**: 主应用 target ← ShareExtension（app-extension 嵌入）；ShareExtension ← 7 个共源文件（CaptureTypeInference/CapturePayload/LibraryItem/UserMark/ProjectStatus/URLNormalizer/ChannelDirectoryStore）；主 target ← ShareSubmission.swift + ShareFailureReason.swift（反向共源进主 target）；CuratorTests ← Curator（TEST_HOST）；Curator/Resources/extractor-bundle.js ← extractor（rolldown，手动同步）。**android/ :app 单模块完全独立，未接入 build.sh 流水线**（构建/单测走 `cd android && ./gradlew assembleDebug` / `testDebugUnitTest`，README 在案）。

### APIs Discovered
- 回环收录通道 — `Curator/CaptureChannels/CaptureServer.swift` — 3 端点（GET /health、POST /capture multipart、POST /mcp JSON-RPC），端口 43180
- 远程只读 API（新）— `Curator/RemoteRead/` — 5 端点（GET /api/v1/tree | /api/v1/items | /api/v1/items/{id} | /api/v1/search | /api/v1/images/{id}），端口 43181，X-Curator-Token 准入
- MCP 工具面 — `Curator/MCP/` — 10 工具（search/tree/list_inbox/get/create/update/move/propose_move/about/delete），stdio + 回环双代际
- Android 侧消费面 — `android/.../data/ReadApi.kt` — Retrofit 五方法与服务端五端点同形；`ApiFactory` 统一注入 X-Curator-Token
- 扩展回环协议 — `ShareExtension/ShareSubmission.swift` — multipart boundary `curator-share-extension`、部件 payload(JSON)+image(可选)、零队列零重试

### Frameworks & Libraries
- Swift 6.0 — macOS 15.0（MainActor 默认隔离 + Approachable Concurrency）
- SwiftUI + AppKit（非激活 NSPanel）+ WebKit（四隔离 WKWebView 家族）+ Network.framework（手写 HTTP/1.1 帧）+ CoreImage（QR 生成）
- Kingfisher 8.x / Pulse 1.x / swift-cmark 0.9.x（SPM）
- Kotlin 2.2.20 + Jetpack Compose（BOM 2025.10.01，Material3）— 新
- Retrofit 2.11.0 + okhttp 4.12.0 + kotlinx-serialization-json 1.9.0（数据面）— 新
- Coil 2.7.0（图片）/ zxing-android-embedded 4.3.0（扫码）/ compose-richtext 1.0.0-alpha02（markdown 渲染）/ DataStore Preferences 1.1.7（连接持久化）/ WindowSizeClass（pad 双栏）— 新
- TypeScript 5.9.2 + @mozilla/readability 0.6 + turndown 7.2.5（extractor）

### Test Coverage
- **Test Directories**: CuratorTests/（38 文件 / 335 `func test` + Fixtures/ 日报样本）、CuratorUITests/（2 文件 / 6 用例）、extractor/tests/（9 `it`）、android/app/src/test/（4 类 / 21 用例：ConnectionPayloadTest 6、DtoTest 5、PaginationTest 4、RepositoryTest 6，MockWebServer 桩网络面）
- **Test Frameworks**: XCTest（Swift，覆盖率开）、vitest + jsdom（extractor，content/ lines ≥80）、JUnit4 + kotlinx-coroutines-test + MockWebServer（android）
- **Coverage Config**: 门 A `-enableCodeCoverage YES`（Swift 无阈值门）；extractor coverage thresholds lines 80；Android 无覆盖率门

### Code Quality Indicators
- **Linting**: swiftformat（门 C --lint）+ swiftlint（门 D，included 白名单 Curator/CuratorTests/ShareExtension，**android/ 与 extractor/ 不在 Swift lint 面**）；extractor prettier（门 C）
- **CI/CD**: 无远端 CI；build.sh 内联五门（C/D/A/A′ tsc/A″ vitest）→ archive → 真签名 → DMG keep-last → /Applications → 冒烟 → 重启正式实例
- **Documentation**: 中文注释密度极高且带 FR/BR/AC/NFR/契约编号；README.md（新，Android Reader 双端使用 + 构建说明）；DESIGN.md/AGENT-FLOW-SKELETON.md 根文档；MCP about 工具协议级自文档

### Technical Debt Signals
1. **android/ 未进 build.sh 流水线**：gradle 构建/单测与 Swift 门完全脱钩，发布流水线不验证 Android 面（无 gradle 门集成；测试执行口径靠单独 gradle 门）。
2. **extractor-bundle.js 手动同步**：改 extractor.ts 后忘跑 scripts/build-extractor.sh 会引擎漂移（注释明示）。
3. **旧代 SwiftData 核心整套并存**：迁移/导出专用但常驻主 target。
4. **`LibraryStore.defaultRootPath = ~/Documents/Learn/macos`**：旧代硬编码路径残留。
5. **Curator.xcodeproj 与 extractor-bundle.js 生成物提交进仓**。
6. **MCP 读面无分页**（list_inbox 截 200、search 上限 100）——Android Reader 已绕开此限制走 /api/v1/ 分页（50/200），但 MCP 侧仍未改。

## Handoff Summary
- **Intent-relevant finding**: **/capture 通道在当前形态下 Android 设备直连不可达**——收录通道 `CaptureServer` 只绑回环（`parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", ...)`，`Curator/CaptureChannels/CaptureServer.swift:146`，内核层排除对外网卡），且 Host 头白名单只认 `127.0.0.1` 或 `127.0.0.1:<boundPort>`（`CaptureServer.swift:242-244`）。Android 经 Tailscale 访问 `http://100.x.x.x:43180/capture` 会在绑定点直接连不上；即便换绑，Host 校验也会 401。**但新 intent 所需的全部积木已在库里**：(a) `RemoteRead/RemoteReadEngine.swift` 已示范 tailnet 绑定模式（`TailnetInterface.isTailnetIPv4` 100.64.0.0/10 判定 + requiredLocalEndpoint 绑 tailnet IP）；(b) /capture 协议本身零凭据（`X-Curator: 1` 通道头 + multipart 部件 `payload` JSON + 可选 `image`，限额 image 10MB / payload 1MB，响应 `{outcome, item{canonicalKey,type,title,url}}`）；(c) Android 端已有扫码配对（zxing ScanContract）、`ConnectionPayload {v,host,port,token}` 解析/持久化（DataStore）、OkHttp/Retrofit 组装（`ApiFactory` token 拦截器）——share target 只需新增 multipart 提交端（注意 boundary/部件名/通道头三处对齐）与 token 准入对齐；(d) 远程只读面的 QR 载荷 `{v:1,host,port,token}`（`RemoteReadPairing.payload`）与设置页（RemoteReadSettingsPane）是「扫码连接配置」的现成复用面——share target 若走同一 QR/手动配置，Android 端 ConnectionStore 无需新表。
- **Risks / follow-up**:
  1. 收录通道若为 Android 直连改绑 tailnet/放宽 Host 白名单，必须保持「网页免预检投毒」防线语义（`X-Curator: 1` 自定义头网页 form 发不出）——放宽 Host 时通道头仍是结构性门槛；是否给 /capture 加 token 是架构裁决点（brief 倾向零配对复用）。
  2. RemoteReadServer 固定端口 43181、CaptureServer 固定端口 43180，两服务完全独立（不共享路由/token）——Android share target 复用哪个端口面、还是新开第三个监听面，是 2.3 架构阶段的显式决策。
  3. Android 端 `usesCleartextTraffic="true"`（明文 http 到 100.x 私网段）已是既定裁决（Manifest 注释 NFR4）；share target 沿用同口径即可，勿引入 https 要求。
  4. 提交结果「就地反馈」可复用 ShareFailureReason 四态语义（appNotRunning/channelUnreachable/serverRejected/invalidItem）——服务端错误形状保持 `{error:...}` 单字段。
  5. Android 工程不在 build.sh 门内；本轮生成的契约测试（如 share target 提交端）按 Testing Posture 写而不自跑，执行收口单独 gradle 门。
