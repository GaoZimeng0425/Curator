# 代码生成计划 — u3-inline-player

## Summary

- Builds: 详情页内嵌播放器(VideoPlaybackArea 五态 + BilibiliPlayerView WebView 封装 + videoSupport/shouldBecomeUnavailable/allowsMainFrameNavigation 三纯函数 + play*/unavailable token)
- Touches: 新增 Curator/Views/Wiki/VideoPlaybackArea.swift、BilibiliPlayerView.swift、CuratorTests/InlinePlayerTests.swift;修改 WikiDetailView.swift(挂点)、Design.swift(token)、BilibiliVideoLink.swift(仅头注释更正,C2 回签)
- Tests: ~14 个 XCTest 值驱动用例(五态判定/导航矩阵/不可用判定/token),写而不执行(测试契约 custom)

## Testing Contract

## Testing Contract

```json
{
  "version": 1,
  "methodology": "custom",
  "source": "team",
  "ordering": "每个功能块内,行为变更与契约用例的增补/更新**同批交付**(先钉或同步钉语义,不允许只改实现);随后以 `xcodegen generate` + `xcodebuild build` 编译通过作为本功能块的验证完成线,界面效果由用户在检查点眼验;全量测试执行不作为日常步骤,仅在用户点名或 build.sh 发布门时发生。测试失败时修实现或升级契约,NEVER 删除、跳过或放宽用例与 fixture 断言来让变更变绿(project.md 既有 NEVER,继续有效)。",
  "scope": "feature",
  "test_strategy": "standard",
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
    "strategy": "standard",
    "strategy_volume": [
      "Five to eight tests per component.",
      "Unit tests plus integration tests for key boundaries.",
      "Add E2E, performance, or security tests when requirements demand them."
    ],
    "scope_floor": [
      "Meet an 80% line-coverage floor.",
      "Run the selected tests in CI before merge."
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
  "input_sha256": "sha256:35dec225ecd855b9a876529b2d4aa46013eb55d0f9f7f53d24dbebe260162683",
  "contract_sha256": "sha256:ef0eb18c84658c44501c63c1fb59a6f07b444ca071c437e0259a5fc98d5dc091"
}
```

## Steps(实现步骤;每步完成即勾选)

- [ ] Step 1 · Design token:Palette.unavailableScrim/playButtonScrim(black 0.4)、Metrics.playButtonSize(44)、playIconScale(1.06)、Animation.playButtonHover(smooth 0.15)、Typography.unavailableText(13pt 次要色口径)。〔FR5.3 同族,NFR5〕
- [ ] Step 2 · 三纯函数(入 VideoPlaybackArea.swift 或独立文件,nonisolated):`videoSupport(from:)`(BV 直链 playable/av·b23 degraded/其它含 ss·ep·live hidden)、`shouldBecomeUnavailable(outcome:)`(四输入)、`allowsMainFrameNavigation(navigation:isFirstLoad:)`(首载 allow;外部 link-activation cancel;*.bilibili.com 非 link-activation allow——两格补全:非 bilibili 域非 link-activation=cancel、首载后同域 link-activation=allow 站内交互;「站内跳转放宽」偏差与 C2 回签记入注释)。〔C2 回签版/PR4.4/PR4.2/评审 New-1〕
- [ ] Step 3 · BilibiliPlayerView(新):NSViewRepresentable;WKWebView config:javaScriptEnabled=true、websiteDataStore=.nonPersistent(独立实例不复用正文池);导航代理接 allowsMainFrameNavigation(外链 NSWorkspace);dismantleNSViewCoordinator→stopLoading;转 unavailable 时同步 stopLoading(评审 New-2:防迟到起播有声残留);超时计时器(10s 无 didCommit,计时器于 didCommit/视图移除取消)。〔NFR-S1/S2/P1,PR4.8〕
- [ ] Step 4 · VideoPlaybackArea(新):五态视图(cover=KFImage+播放键 44pt hover 1.06;playing=换入播放器;unavailable=压暗+文案 unavailableText+「在 B 站打开」;degraded=胶囊;无 cover 可播=胶囊「在 Curator 中播放」——线框 M2 文案,评审 New-3);卸载=item.id 变化/Esc 全态归零。〔US4.1/AC4.1.1-4.1.6〕
- [ ] Step 5 · WikiDetailView 挂点:描述与正文间插 VideoPlaybackArea;BilibiliVideoLink.swift 头注释旧口径更正(C2 回签,L7-8 一带;记入 manifest)。〔AC4.2.x/回签承诺〕
- [ ] Step 6 · 契约测试(新文件 CuratorTests/InlinePlayerTests.swift,~14 用例):videoSupport 七类(BV/av/b23/ss/live/非B站/nil);allowsMainFrameNavigation 矩阵(首载/外部 link-activation/同域续载/非 bilibili 非 link-activation/首载后同域 link-activation 五轴);shouldBecomeUnavailable 四输入;token 存在性。〔PR4 全钉桩面〕
- [ ] Step 7 · 验证线:xcodegen generate + xcodebuild build 过;swiftformat/swiftlint 零新违规;测试不执行。
- [ ] Step 8 · 文档:code-summary.md、traceability.json、source-manifest.json(含 BilibiliVideoLink.swift 注释更正)。

## Story-to-Step 追溯

US4.1→Step2/3/4;US4.2→Step2(degraded)/Step5;NFR4→Step3/4;NFR5→Step1/4。

## 不做(本单元)

出网换 bvid(播放路径纯静态)、URLNormalizer/MetadataFetcher 改动、新依赖、测试执行、u1/u2 成果改动(BilibiliVideoLink 仅注释)。
