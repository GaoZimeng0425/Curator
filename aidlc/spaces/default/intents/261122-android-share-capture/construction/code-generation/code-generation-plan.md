# Code Generation Plan — Android 分享收录 + 手机分类

## Summary

- Builds: Mac 端 tailnet 手机写面（POST `/api/v1/capture` + `/api/v1/move`，token 准入，与读面同端口同 token）+ Android 分享收录入口（分享面板/可选目录/就地反馈）与详情页「移动到…」（共用目录选择器）
- Touches: `Curator/RemoteRead/`（引擎收体 + 两路由 + DTO）、`Curator/CaptureChannels/CaptureServer.swift`（抽共享收录管线）、`CuratorTests/`（新增写面契约用例文件）；`android/`（data 层 DTO/API/Repository、share 入口、共用目录选择器、详情页接线、manifest）
- Tests: ~13 个新契约用例（Swift XCTest ~8 + Kotlin JUnit ~5），按团队裁定**写而不自行执行**，执行收口 build.sh 门 A / 用户点名；Mac 验证线 = `xcodegen generate` + `xcodebuild build` 编译通过，Android 验证线 = `gradlew compileDebugKotlin` 编译通过

## 设计定夺（来自 requirements.md 开放问题）

**手机写面挂现有 RemoteRead 面**（扩两路由），不建第三服务：一个端口（43181）、一份 token、一份 QR 载荷——v0.2.0 已保存的扫码连接配置**原样可用**（无 writePort 新键，FR1.4 的重扫引导仅为健壮性兜底）。Key Design Decision #3「回环即写边界、tailnet 即读边界」修订为「回环写面（本机通道）+ tailnet 写面（手机，token 准入）+ tailnet 读面」；`/api/v1/` 命名空间内新增两个 POST 路由，GET-only 姿态收敛为「POST 仅限两个写路由」。移动语义逐字对齐 MCP `move` 工具（相对根/目录不存在则创建=唯一建目录口子/拒绝绝对路径与 `..`/id 恒定）。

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

## 实施步骤

契约口径：custom（实现与契约用例**同批交付**，不做 layer-local TDD；测试不自行执行）。测试基建现役齐备（XCTest + JUnit/gradle），无新配置——runner 就绪核验并入步骤 5/10。

- [x] **Step 1**（FR1.7）：从 `CaptureServer` 抽出共享收录请求管线（multipart 部件解析 → `CapturePayloadWire` 解码 → `WikiCaptureSubmitting` 编排 → `{outcome,item}` 响应 / 413/400/500 错误体），回环 `/capture` 改为消费该管线、行为逐字节不变（存量 19 个 CaptureServer 用例语义全数保留）。
- [x] **Step 2**（FR2.1·NFR1）：`RemoteReadEngine` 支持 POST 收体——仅 `/api/v1/capture` 与 `/api/v1/move` 两路由按 Content-Length 读体（沿用 16KB 头上限、image 10MB + payload 1MB + 4KB 闸门，先回 413 再断连）；其余方法/路径维持现役 404 姿态；token 恒定时间比较先于路由的全局准入不变（手写 HTTP/1.1 帧改动集中在引擎收体一路，串行队列封闭约定不破）。
- [x] **Step 3**（FR2.2·FR1.3·NFR2）：`POST /api/v1/capture` 端点——准入 = token（全局）+ `X-Curator: 1` 通道头（写路由保留通道头语义）；经 Step 1 共享管线收录（5s 预算竞速语义同回环面，「回 500 但已入库」合法终态）；响应与回环 `/capture` 同形（`{"outcome":"created"|"existing","item":{...}}`）。（2026-11-23 编排裁定：payload 增**可选** `destDir` 字段直达落盘点——目录语义与 move 一致，回环通道不携带、行为逐字节不变。）
- [x] **Step 4**（FR2.2）：`POST /api/v1/move` 端点——JSON 体 `{id,destDir}`；移动语义对齐 MCP `move`（相对根、目录不存在则创建=唯一建目录口子、拒绝绝对路径与 `..`、id 恒定）；响应 `{"moved":true,"path":"<相对路径>"}`，拒绝时 400 `{"error":"bad-request"}`、条目不存在 404。（2026-11-23 编排裁定：move 与 capture 一致要求 `X-Curator: 1` 通道头，缺失与错 token 同一份 401 同构字节。）
- [x] **Step 5**（ALWAYS 契约纪律）：Swift 契约用例**与 Step 2-4 同批**——新增 `CuratorTests/RemoteReadWriteFaceTests.swift`（复用现役 RemoteRead 测试基建：hostProvider/portProvider 注入 127.0.0.1 + 随机端口、临时目录 FileStore、`WikiCaptureSubmitting` 桩），~8 用例钉死：无/错 token 401 同构、capture 200 created、capture 判重 existing、缺 `X-Curator` 头 401、image 超 10MB 413、move 200 建目录、move 拒 `..` 与绝对路径、其他 POST 路径 404；同时核验 GET 五端点行为回归不变（runner 就绪核验并入本步，精确命令记入 unit-test-instructions.md）。（2026-11-23 裁定补三条：带 destDir 的 capture 落指定目录、零 destDir 仍落 `_inbox` 回归钉住、move 缺通道头 401；`RemoteReadTests` POST 钉桩同步升级为「除两写路由外 POST 404」。）
- [x] **Step 6**（FR1.3·FR2.2）：Android 数据面——`Dto.kt` 增 `CaptureOutcome`/`ItemRef`/`MoveRequest`/`MoveResult`（`@Serializable`，`ignoreUnknownKeys`，与服务端逐字段同名）；`ReadApi.kt` 增 `@Multipart capture`（payload+image 两 Part）与 `@POST move`（两方法显式 `X-Curator: 1` 头，token 由既有拦截器注入）；`LibraryRepository.kt` 增 `submitCapture`/`moveTo`（异常折叠沿用四类 LibraryError）。
- [x] **Step 7**（FR1.2）：Android `ShareContentMapper` 纯函数（enum 命名空间风格对齐 Kotlin 侧惯例）——分享内容 → multipart 载荷映射，优先级 URL > 图片 > 文本（http(s) 文本→url、否则 name；图片→imageData 字节），镜像 `ShareSubmission` 语义，不预设 `suggestedType`。
- [x] **Step 8**（FR1.1·FR1.4·FR1.5·FR1.6）：Android 分享入口——新增 `share/ShareActivity.kt`（Compose 面板：预览、目录下拉可空、提交、✓/错误就地反馈、失败给「打开 Curator Reader」出口、绝不自动重发；未连接或旧配置缺写面信息 → 「在 Curator Reader（重新）扫码连接」引导态）；`AndroidManifest.xml` 注册 ACTION_SEND / ACTION_SEND_MULTIPLE intent-filter（text/plain、image/*）；提交按钮等关键交互件加 `Modifier.testTag`。（2026-11-23 编排裁定：manifest 只注册 `ACTION_SEND` 单条分享，不注册 `ACTION_SEND_MULTIPLE`——多条分享在范围外清单。）
- [x] **Step 9**（FR3.1·FR3.2）：Android 共用目录选择器 + 详情页移动——新增 `common/DirectoryPicker.kt`（现读 `GET /api/v1/tree`，层级展开选择；读取失败回退一键收 `_inbox/`，分享面板不阻断收录）；`DetailScreen.kt` 增「移动到…」入口接选择器，移动成功后经既有状态流即时更新（无轮询）。
- [x] **Step 10**（ALWAYS 契约纪律）：Android 契约用例**与 Step 6-9 同批**——`ShareContentMapperTest`（URL/文本→url、非 http 文本→name、图片→imageData、优先级次序 ~4 用例）+ `DtoTest` 增写面 fixture（CaptureOutcome/MoveResult 反序列化钉漂移 ~2 用例）。（落位按 unit-test-instructions：`data/ShareContentMapperTest.kt` 5 用例 + `data/DtoWriteFaceTest.kt` 4 用例 + capture-outcome/move-result 两份 fixture。）
- [x] **Step 11**（ALWAYS 验证口径）：构建配置与编译验证——动了文件结构先 `xcodegen generate`；Mac 侧 `xcodebuild build` 编译通过；Android 侧 `./gradlew :app:compileDebugKotlin` 编译通过；**不运行任何测试**（执行收口 build.sh 门 A / 用户点名）。（实测 2026-11-23：`xcodebuild build`（Debug）BUILD SUCCEEDED + `build-for-testing` 编译测试 target 不执行 TEST BUILD SUCCEEDED + `./gradlew :app:compileDebugKotlin :app:compileDebugUnitTestKotlin` BUILD SUCCESSFUL；swiftformat --lint 0 文件待格式化、swiftlint 退出码 0——全程未执行任何测试。）

## 增补批次（2026-11-23 用户裁决：优化并入本轮，Step 12-18）

> 依据：requirements.md 增补 FR4（分类浏览·欠账补录）/FR5（UI 打磨）/FR6（工程项）。原 Step 1-11 已完成并保留；本批次为增量，同批交付契约用例。

- [x] **Step 12**（FR4.1）：Mac 只读面过滤——`items` 增 `tag`/`starred`/`status` 过滤参数（与分页正交，服务端内存投影过滤）；新增 `GET /api/v1/tags`（标签全集+计数降序）；`RemoteReadRouter` 两路由扩展 + 同批契约用例（过滤命中/无命中/tags 计数序/非法 status 忽略）。
- [x] **Step 13**（FR4.2·FR4.3）：Android 浏览维度——抽屉增「浏览」段：标签列表（含计数，现读 tags 端点）+ 星标 + 状态四段入口；`AppViewModel` 列表态扩展过滤维度；列表标题显示过滤态（如「#rust」/「★」/「在用」）+ 一键清除回「全部」。
- [x] **Step 14**（FR5.1）：详情页头图——`ItemDetail` 封面（本地 image 优先/cover URL）顶部 16:9 大图（圆角 16dp、Coil）；无封面不占位。
- [x] **Step 15**（FR5.2·FR5.3·FR5.4）：列表三件——时间分节吸顶（今天/昨天/本周/更早，stickyHeader）；下拉刷新（M3 PullToRefresh，目录态/过滤态均刷新第一页）；首屏骨架（4 行 Surf 色卡片占位）。
- [x] **Step 16**（FR5.5）：pad 双栏左栏窄态适配（Expanded 下限宽度保障与内容收缩策略）。
- [x] **Step 17**（FR6.1·FR6.2）：工程两件——明文收紧按编排裁定落代码级强制（networkSecurityConfig 不支持 CIDR 网段：`ConnectionPayload.parse` 校验 host ∈ 100.64.0.0–100.127.255.255，范围外 null + UI 定点文案；保留全局 cleartext，Manifest 注释记录取舍）+ build.sh 增门 B（JAVA_HOME 注入 + `assembleDebug` + `testDebugUnitTest`，置于门 A″ 后，日志留痕 .build/gate-android.log）。
- [x] **Step 18**（收尾）：`xcodegen generate` + Mac 编译通过 + Android 编译通过；README 增补（过滤浏览说明/build.sh 门 B）；更新 code-summary 与 traceability（FR4-6 全 OK 映射）。（实测 2026-11-23：`xcodebuild build`（Debug）BUILD SUCCEEDED + `build-for-testing` TEST BUILD SUCCEEDED + `./gradlew :app:compileDebugKotlin :app:compileDebugUnitTestKotlin` BUILD SUCCESSFUL；swiftformat --lint 0/130 待格式化、swiftlint 退出码 0——全程未执行任何测试。）
