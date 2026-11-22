# Code Generation Plan — 261122-android-viewer（零单元，express）

## Summary

- Builds: macOS 只读 API 面（tailnet 监听 + token 准入 + QR 配对设置页）+ 全新 Android Kotlin/Compose 只读客户端（扫码连接、目录/列表/详情/搜索、B 站内嵌播放、原文切换、手机单栏优先 pad 双栏）
- Touches: 新增 `Curator/RemoteRead/`（服务/token/DTO/路由）；`SettingsPanes` 增「远程只读」页、`CuratorApp` 装配小改；`CuratorTests/RemoteReadTests.swift` 新契约用例；新建 `android/` Gradle 工程（:app 单模块）
- Tests: Swift 契约用例约 10 条（token 准入/分页/树/详情/搜索/图片路径安全——写而不自跑，build.sh 门 A 收口执行）；Android 单测约 6-8 条（QR 载荷/DTO 解析/分页边界/仓库 401 映射——Gradle testDebugUnitTest，写而不自跑）

## Testing Contract

```json
{
  "version": 1,
  "methodology": "custom",
  "source": "team",
  "ordering": "每个功能块内,行为变更与契约用例的增补/更新**同批交付**(先钉或同步钉语义,不允许只改实现);随后以 `xcodegen generate` + `xcodebuild build` 编译通过作为本功能块的验证完成线,界面效果由用户在检查点眼验;全量测试执行不作为日常步骤,仅在用户点名或 build.sh 发布门时发生。测试失败时修实现或升级契约,NEVER 删除、跳过或放宽用例与 fixture 断言来让变更变绿(project.md 既有 NEVER,继续有效)。",
  "scope": "express",
  "test_strategy": "minimal",
  "project_type": "brownfield",
  "applicable_notes": [
    {
      "layer": "org",
      "text": "We treat tests as a first-class deliverable in every Bolt. The specific\nmethodology (TDD, BDD, ATDD, or classic test-after) is affirmed at\npractices-discovery and recorded in `team.md` under this heading with explicit\n`Methodology` and `Ordering` fields; Code Generation resolves those fields\nindependently from coverage, tooling, and scope notes.\n\nWhen no posture has been affirmed, our default per scope is:\n- **Methodology**: test-after\n- **Ordering**: implement each applicable testable layer, then write and run\n  that layer's tests.\n- `mvp`, `enterprise`, `feature`, `infra`, `classic` add an 80% line-coverage\n  floor and CI execution before merge.\n- `bugfix`, `security-patch` add a targeted regression for the specific\n  bug/vulnerability and require the existing suite to remain green.\n- `express` uses the Minimal strategy: requirement-driven unit tests (one per\n  requirement, with a happy-path floor per component); existing tests remain\n  green.\n- `poc`, `refactor`, `workshop` add no extra new-test floor and require the\n  existing suite to remain green.\n\nThe active `Test Strategy` still applies in every scope and determines test\nvolume/types. Scope floors are additive; they never reduce or replace the\nselected strategy.\n\nBuild and Test verifies defined coverage floors and affirmed quality targets;\nthey may not be weakened to make a step pass.\n\nAffirm a stricter posture in `team.md` if the team commits to one."
    },
    {
      "layer": "team",
      "text": "- **Methodology**: custom\n- **Methodology evidence**: 契约测试与实现同步交付、但**测试写而不自行执行**——行为变更仍须同步增补/更新契约用例(设计时先钉语义,「改行为必改/增测试」的纪律不变);测试的**执行**默认不发生,收口到两个出口:用户点名运行,或 build.sh 正式发布时的发布前门(门 A `xcodebuild test` Swift 全量 / 门 A′ wxt+tsc build / 门 A″ vitest+coverage)。TDD 的红绿重构循环在日常开发中不执行(不跑测试即无红绿信号),故不取 tdd 名义,以 custom 如实记录这一「编写照契约纪律、执行收口发布门」的双层口径。裁定依据:仓库根 `AGENTS.md`(2026-11-12 用户指令,晚于基线访谈 Q3=B 的 TDD 确认,就执行口径构成最新裁定):「用户不明确说跑,就不跑任何测试——单测与 e2e/UI 测试都包括在内」「改代码的验证口径:动了文件/目录结构后 `xcodegen generate`;`xcodebuild build` 编译通过即可。界面效果由用户在检查点眼验」;背景:「测试宿主是未签名 Debug 构建,跑单测会触发『文稿』文件夹的系统授权弹窗;且历史上自行跑测试产生过环境红绿噪音」。存量测试形态(CodeKB `code-quality-assessment.md`,2026-11-18):Swift 单测 30 文件 251 用例(契约钉桩、fixture 驱动、临时目录注入)+ UI lite audit 2 文件 6 用例 + extension Vitest 5 文件 49 用例——全部为「写而在场」的契约资产,执行由 build.sh 门 A/A′/A″ 与用户点名触发。build.sh 内联双栈门(含测试门)默认必跑、`--skip-gates` 仅限冒烟/调试、正式发布禁止(project.md `## Testing Posture` 既有规则,2026-11-01 learned,不冲突、继续有效)。\n- **Ordering**: 每个功能块内,行为变更与契约用例的增补/更新**同批交付**(先钉或同步钉语义,不允许只改实现);随后以 `xcodegen generate` + `xcodebuild build` 编译通过作为本功能块的验证完成线,界面效果由用户在检查点眼验;全量测试执行不作为日常步骤,仅在用户点名或 build.sh 发布门时发生。测试失败时修实现或升级契约,NEVER 删除、跳过或放宽用例与 fixture 断言来让变更变绿(project.md 既有 NEVER,继续有效)。\n- **质量门槛与覆盖率**: 维持基线访谈 Q4=A 的裁定——不搭 CI,质量门在本地 build.sh 发布前门;80% 行覆盖率保留为**目标值**(访谈确认未降),现状如实:build.sh 门 A 开 `-enableCodeCoverage YES`(xcresult 留档)、extension 走 vitest coverage-v8,但**无最低阈值门**(CodeKB `code-quality-assessment.md`),覆盖率数值由发布时人工查看留档。\n- 存量测试基线(2026-11-18):套件分布——MigrationRunner 21、WikiMCPServer 20、CuratorTests.swift(URLNormalizer/DailyReportParser/AppModel 等)19、CaptureServer 19、FrontmatterCodec 17、ShareSubmission 15、MetadataFetcher 15、FileStore 9、MarkdownHTML 9、ImageStore 9、MultipartParser 8、LibraryCoreStore 8、LogoStore 7、其余 2–6;extension 侧 captureClient 12、pairing 12、popupState 11、extractor 7、typeInference 7(含回环目的地 pinning 测试)。已知缺口:macOS XCTest 缺 `performAccessibilityAudit`,UI 测试降级为标签/命中区 lite 走查(偏差说明在文件头);覆盖率无阈值门(见上)。"
    },
    {
      "layer": "project",
      "text": "- build.sh 内联全量双栈门且默认必跑（--skip-gates 仅限冒烟/调试，正式发布禁止使用）——无 CI 单人场景下这是「发布=门全绿」的唯一强制位，不得为提速跳过。 (learned 2026-11-01)"
    }
  ],
  "obligations": {
    "strategy": "minimal",
    "strategy_volume": [
      "One verifiable test per requirement at the narrowest effective level.",
      "At least one happy-path unit test per component.",
      "Unit tests are the default; a bugfix/security scope floor may require an integration or E2E regression when that is the narrowest level that reproduces the defect."
    ],
    "scope_floor": [
      "Keep the existing test suite green.",
      "This scope adds no extra new-test floor beyond the selected test strategy."
    ],
    "combination_rule": "Apply every selected-strategy obligation and every scope-floor obligation; neither replaces the other, and a targeted scope regression may add the narrowest necessary test type beyond the strategy default."
  },
  "plan_profile": {
    "methodology": "custom",
    "runner_step": "Verify the existing test runner/configuration and record the exact unit-scoped command.",
    "runner_ready_before_first_test": true,
    "testable_layers": [
      "Data model / database behavior",
      "Repository / data access",
      "Business logic",
      "API / endpoint",
      "Frontend behavior"
    ],
    "steps": [
      "Project structure and production configuration skeleton.",
      "Verify the existing test runner/configuration and record the exact unit-scoped command.",
      "Custom ordering - 每个功能块内,行为变更与契约用例的增补/更新**同批交付**(先钉或同步钉语义,不允许只改实现);随后以 `xcodegen generate` + `xcodebuild build` 编译通过作为本功能块的验证完成线,界面效果由用户在检查点眼验;全量测试执行不作为日常步骤,仅在用户点名或 build.sh 发布门时发生。测试失败时修实现或升级契约,NEVER 删除、跳过或放宽用例与 fixture 断言来让变更变绿(project.md 既有 NEVER,继续有效)。",
      "Implementation and tests - preserve that exact ordering; do not convert it to layer-local TDD.",
      "Environment/build configuration.",
      "Documentation and traceability."
    ]
  },
  "input_sha256": "sha256:719b6abd87dd96f24daef77b27b8831285a3c43e366cb4f8a6c10af21ab1f900",
  "contract_sha256": "sha256:50b7dabc0321fbca158ce47107015b36ff2439eca4514f82334271e200a7c850"
}
```

## 设计基线（本计划锁定的实现口径）

- **服务面**：独立 `Curator/RemoteRead/`，不改动 CaptureServer（/health /capture /mcp 行为零变化）。`RemoteReadServer` 用 NWListener 绑定 Tailscale 接口（getifaddrs 枚举 100.64.0.0/10 IPv4；未检测到则服务不启动、设置页提示「未检测到 Tailscale」）；HTTP/1.1 Content-Length-only 手写小帧面（沿用 CaptureServer 已验证的帧模式）；token 恒定时间比较、失败同构 401 防探测。
- **端点**（JSON, `/api/v1/` 前缀）：`tree`（目录树+计数）、`items?dir=&page=&pageSize=`（分页，默认 50、上限 200，不受 MCP 200/100 截断约束）、`items/{id}`（frontmatter 元数据+正文 markdown）、`search?q=&page=`（复用 WikiQuery 权重语义，Mac 端执行）、`images/{id}?kind=cover|preview`（库内本地图片字节下发；远程封面 URL 直接随 JSON 下发由端侧加载——Mac 不新增出网点）。
- **数据源**：全部读自与 UI/MCP 同一 `WikiLibrary` 内存投影（MainActor hop 与 CaptureServer 同法）。
- **QR 配对**：设置页 CoreImage CIQRCodeGenerator 生成，载荷 `{v:1, host, port, token}`；token 存 App Support（0600），可再生成即吊销旧值。
- **Android**：`android/` 新 Gradle 工程（:app 单模块，applicationId `dev.curator.reader`），Kotlin 2.x + Compose BOM + Material3，minSdk 26 / compileSdk 36 / targetSdk 36，debug-only。依赖：Retrofit + kotlinx-serialization、Coil、zxing-android-embedded（扫码）、richtext-commonmark（markdown 渲染）、androidx.window（WindowSizeClass）、navigation-compose。JDK 用 Homebrew OpenJDK 17（JAVA_HOME 注入说明见 unit-test-instructions）。
- **界面**：手机单栏（树抽屉+列表+详情页跳转）优先；pad 扩展态 list-detail 双栏；错误态=明确错误屏+重试+改配置，无缓存内容。
- **验收口径**：macOS 侧每功能块 `xcodegen generate` + 编译通过，整轮 `./build.sh` 到绿（门 A 自动执行新契约用例）；Android 侧 `./gradlew assembleDebug` 产出 APK；界面效果用户眼验，不自测 UI。

## 实施步骤

- [ ] **Step 1 · macOS token 存储**（FR1.4/NFR1）：`RemoteReadTokenStore`（生成/持久化 0600/吊销）+ 同批契约用例（生成长度与字符集、吊销后旧 token 失效）。
- [ ] **Step 2 · macOS DTO 与路由纯函数层**（FR1.2/FR1.3/NFR1）：`RemoteReadModels`（Tree/ItemSummary/ItemDetail/SearchResponse/Page meta，Codable）+ `RemoteReadRouter`（路径解析、分页参数钳制、路径安全化拒绝 `..`、401 同构中间件骨架）+ 用例（分页边界、路径安全、路由分派）。
- [ ] **Step 3 · macOS 服务引擎**（FR1.1/NFR1）：`RemoteReadServer`（tailnet 接口发现、NWListener、手写 HTTP/1.1 帧收发、token 恒定时间校验、统一 401、优雅 stop）+ 用例（无 token/错 token/对 token 三态、401 响应体同构、tailnet 地址枚举纯函数）。
- [ ] **Step 4 · macOS 读端点接线**（FR1.2/FR1.3/FR1.5/FR3/FR4）：tree/items(分页)/items/{id}/search(经 WikiQuery)/images(本地字节) 接 `WikiLibrary` 投影 + 用例（树结构、分页首/次/越界页、detail 格式、search 参数透传、images 只读库内路径）。
- [ ] **Step 5 · macOS 设置页与装配**（FR1.4/FR8 前置）：`SettingsPanes` 增「远程只读」页（开关、QR 展示、token 再生成、tailnet 地址/未装 Tailscale 提示）+ `CuratorApp` 按 UserDefaults 开关 start/stop；`xcodegen generate` + 编译通过。
- [ ] **Step 6 · macOS 整轮验证**：`./build.sh` 到绿（AGENTS 口径：门 A 全量单测含新用例、装 /Applications、冒烟、重启正式实例）。
- [ ] **Step 7 · Android 脚手架**（FR2/FR8 前置）：`android/` Gradle wrapper 工程（锁版本）、AGP/Kotlin/Compose BOM/M3、依赖清单落位、debug 构建类型、 JAVA_HOME 说明；`./gradlew assembleDebug` 空壳通过。
- [ ] **Step 8 · Android data 层 + 单测**（FR2.1/FR7.1）：`ReadApi`/`Dto`/`ConnectionStore`(DataStore)/`LibraryRepository` + 单测（ConnectionPayloadTest：QR JSON 解析含容错；DtoTest：fixture 解析；PaginationTest：分页边界；RepositoryTest：MockWebServer happy path + 401 错误映射）。
- [ ] **Step 9 · Android 连接屏**（FR7.1/FR1.4）：扫码（zxing-embedded）+ 手动粘贴回退 + 试连校验（GET tree）+ 连接信息展示。
- [ ] **Step 10 · Android 库浏览**（FR2.1/FR4.1/FR8.1）：目录树（抽屉/可折叠）+ 分页列表（Coil 封面图）手机单栏；下拉/滚动加载下一页。
- [ ] **Step 11 · Android 详情屏**（FR2.2/FR5.1/FR6.1）：markdown 正文（richtext-commonmark）+ 元数据区 + 状态四段文字展示 + B 站条目内嵌 WebView 播放器 + 「正文|原文」切换（隔离 WebView 直载原 URL）。
- [ ] **Step 12 · Android 搜索屏**（FR3.1）：搜索框 + 结果列表（复用列表组件）。
- [ ] **Step 13 · Android pad 双栏**（FR8.1）：WindowSizeClass 扩展态 list-detail 双栏布局。
- [ ] **Step 14 · Android 错误态**（FR7.2/NFR3）：不可达错误屏 + 重试 + 改配置入口；连接状态指示。
- [ ] **Step 15 · Android 构建产出**（Q3 约束）：`./gradlew assembleDebug` 产出 `app-debug.apk`（adb install 路径在文档说明）。
- [ ] **Step 16 · 文档与追溯**：README 增补 Android 构建/扫码连接/两设备 Tailscale 前置说明；写 `traceability.json`（FR/NFR → 文件映射核对）。

## 追溯（步骤 → 需求）

| 步骤 | 覆盖 |
|------|------|
| Step 1-6 | FR1.1-FR1.5、FR3（服务端侧）、FR4（字节下发侧）、NFR1、NFR2、NFR4、约束（不动现有面/build.sh） |
| Step 7-15 | FR2.1/FR2.2、FR3（客户端侧）、FR4.1、FR5.1、FR6.1、FR7.1/FR7.2、FR8.1、NFR2/NFR3/NFR4、Q3/Q4 裁决 |
| Step 16 | 全量追溯核对 |

范围外（不实现）：离线缓存/同步、任何写端点、星标与状态筛选、签名 release、商店发行。
