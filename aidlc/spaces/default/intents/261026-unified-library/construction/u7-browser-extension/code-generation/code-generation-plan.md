# Code Generation 计划 — u7-browser-extension

## Summary

- Builds: **extension/（wxt MV3，独立 npm）**：popupState（五原因状态机+ariaLive 映射+1s 成功停留）、captureClient（multipart 构造+2s AbortController+目的地白名单断言/favicon 唯一豁免）、pairing（配对串解析/GET /health 校验/chrome.storage）、typeInference（u2 规则 TS 复刻，仅展示）、extractor（Readability+3s Promise.race 降级）、popup/options/background 三入口 UI+右键菜单+activeTab/scripting 按需注入；**Swift 顺带四件**：PairTokenStore（pair.json 0600/重置）、CaptureServer 双凭据鉴权（恒定时间∥比对，401 同构不变）、SettingsView 扩展配对区（展示/复制/重置确认）、CaptureService C2 增补（可选 body/title/favicon 进 ItemDraft，favicon base64→ImageStoring）
- Touches: 新目录 `extension/`（wxt 项目+局部 eslint/prettier/vitest 配置+.gitignore 两条目）；`Curator/CaptureChannels/PairTokenStore.swift`（新）；`Curator/CaptureChannels/CaptureServer.swift`（鉴权函数扩展）；`Curator/Views/SettingsView.swift`（配对区）；`Curator/Capture/CaptureService.swift`+`Curator/Models/LibraryItem.swift`（C2 增补可选字段）；`CuratorTests/{CaptureServerTests,CaptureServiceTests}.swift`（扩展用例）；`Curator.xcodeproj/`（xcodegen 重生成——**新 Swift 文件需收录，u5 已实证 sources 声明不自动收录**）
- Tests: 约 30-40 个新测试——extension vitest 五套（popupState 全转移+ariaLive/captureClient multipart+2s 超时+目的地断言/pairing 解析容错/typeInference 表匹配/extractor 3s guard 双路径+静态 fixture）+ Swift 扩展两套（CaptureServerTests +pairToken 200/401 字节级/重置失效/pair.json 0600；CaptureServiceTests +body/title/favicon 进条目回读/favicon 落盘），TDD 红绿重构

## Testing Contract

```json
{
  "version": 1,
  "methodology": "tdd",
  "source": "team",
  "ordering": "每个功能块内先写会失败的测试，再实现至测试通过，随后在保持全量测试绿的前提下重构。",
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
      "text": "- **Methodology**: tdd\n- **Methodology evidence**: 访谈 Q3=B 确认新功能采用 TDD——访谈意图优先于代码侧证据；现有存量代码（基线提交 `ea21600` 将实现与 20 个测试用例一次性入库、git 无红绿交替历史，用例呈契约钉桩形态）为 test-after 风格，增量变更一律按 TDD 执行。\n- **Ordering**: 每个功能块内先写会失败的测试，再实现至测试通过，随后在保持全量测试绿的前提下重构。\n- **质量门槛（本地执行，访谈 Q4=A）**: 不搭建 CI；每个功能块 squash 合入 `main` 前，**在本地运行全部测试并报告覆盖率**；**保留 80% 行覆盖率为目标门槛**（用户未选择降低标准的选项）。**Affirmed deviation**：框架默认（`aidlc/spaces/default/memory/org.md` `## Testing Posture`，feature scope 条目）的「合并前 CI 执行」由用户确认替换为「合并前本地执行」（来源：访谈 Q4）。\n- 存量测试基线：`CuratorTests/CuratorTests.swift` 20 用例 / 5 套件，全部 `@MainActor`、`UserStateStore(inMemory: true)` 隔离（零磁盘副作用），5 个日报样例以 bundle 资源充当格式契约测试；既有全量套件在每次合入前保持绿。已知缺口：UI 层（Views/）零测试；`LibraryStore.scan()` 的目录遍历/权限拒绝路径未测；当前真实覆盖率数值未知（仓库无 xccov/覆盖率配置，见 `code-quality-assessment.md`）。"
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
    "methodology": "tdd",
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
      "Data model / database behavior - Red: write the failing tests and record the failing command output.",
      "Data model / database behavior - Green: implement only enough behavior to pass.",
      "Data model / database behavior - Refactor: improve the implementation while tests stay green.",
      "Repository / data access - Red: write the failing tests and record the failing command output.",
      "Repository / data access - Green: implement only enough behavior to pass.",
      "Repository / data access - Refactor: improve the implementation while tests stay green.",
      "Business logic - Red: write the failing tests and record the failing command output.",
      "Business logic - Green: implement only enough behavior to pass.",
      "Business logic - Refactor: improve the implementation while tests stay green.",
      "API / endpoint - Red: write the failing tests and record the failing command output.",
      "API / endpoint - Green: implement only enough behavior to pass.",
      "API / endpoint - Refactor: improve the implementation while tests stay green.",
      "Frontend behavior - Red: write the failing tests and record the failing command output.",
      "Frontend behavior - Green: implement only enough behavior to pass.",
      "Frontend behavior - Refactor: improve the implementation while tests stay green.",
      "Environment/build configuration.",
      "Documentation and traceability."
    ]
  },
  "input_sha256": "sha256:9c55d195de24877427820616e4a8cb015c2c309646540243fa4bbd5bef0f5519",
  "contract_sha256": "sha256:a7b3372ccb2afa248f92166a3ae6dd9589b4d739ac489e97cc54baa3497735bd"
}
```

## 实施步骤

> 层映射：「Data model/database」= **Swift 顺带数据面**（PairTokenStore pair.json + C2 增补字段进 ItemDraft/CapturePayload）；「Repository」= **captureClient multipart 构造 + pairing 解析**（协议适配纯函数）；「Business logic」= **CaptureServer 双凭据鉴权**（服务端扩展）+ **popupState 状态机**；「API/endpoint」= **C4 消费面集成**（Swift 侧 CaptureServerTests pairToken 全响应面 + C2 增补端到端回读）；「Frontend behavior」= **popup/options/background UI + SettingsView 配对区 + 提取器注入**。

- [x] **Step 1. 工程骨架（双栈）**：`extension/` wxt 项目脚手架（package.json：wxt+vitest+eslint+prettier+typescript；wxt.config.ts：MV3、权限 activeTab/scripting/storage/contextMenus、host 仅 `http://127.0.0.1:*`；局部 .eslintrc/.prettierrc；.gitignore 增 `extension/node_modules/` 与 `extension/.output/`）；`npm install`+`npm run build` 骨架可过；Swift 侧 `PairTokenStore.swift` 空文件占位→`xcodegen generate`（**新 Swift 文件必须重生成收录——u5 裁决 A 实证在案**）→编译可过。
- [x] **Step 2. Runner 验证**：Swift `xcodebuild test -scheme Curator -only-testing:CuratorTests/CaptureServerTests -quiet`（既有 10 绿）；extension `cd extension && npm test`（骨架空套件可跑）。
- [x] **Step 3. 数据层 Red（Swift 顺带）**：`CuratorTests/CaptureServerTests.swift` 扩展——pairToken 通过 /capture 与 /health（200）、pairToken 错误与缺失 401 **字节级与主 token 路径一致**、重置后旧 pairToken 401、pair.json 0600 与原子性（基路径注入临时目录沿 ServerFixtures 惯例）；`CuratorTests/CaptureServiceTests.swift` 扩展——payload 带可选 body/title/favicon 进条目回读断言（文章类型正文可读 AC5.2.1）、title/favicon 扩展侧值优先覆盖抓取值、favicon base64 解码后 ImageStoring 落盘（imageFileRef 非空）、无三字段时既有路径零变化。记录失败输出。
- [x] **Step 4. 数据层 Green（Swift）**：实现 `PairTokenStore.swift`（SecRandom 32B/0600 原子写/重置替换/现读，沿 ChannelDirectoryStore 模式）；`CaptureServer.swift` 鉴权扩展（authorized() 双凭据各自恒定时间比对任一命中；401 构造不变）；`LibraryItem.swift` CapturePayload/ItemDraft 增可选 body/title/favicon（additive）；`CaptureService.swift` submit 接收三字段（body→文章条目、title 覆盖、favicon base64→ImageStoring）。
- [x] **Step 5. 数据层 Refactor**：绿档整理（提取共用 base64 解码等）。
- [x] **Step 6. 仓储层 Red（extension 纯函数）**：`extension/tests/`——captureClient：multipart 构造（boundary/payload JSON/image 部件）、2s 超时（fake timers→timeout）、目的地断言（mock fetch 校验 host==127.0.0.1；favicon 抓取为唯一豁免条目，豁免外非回环即红）；pairing：`host:port:token` 解析容错（缺段/空串/多余空格）、校验流（GET /health+token 头 200/401/网络错三态）。记录失败输出。
- [x] **Step 7. 仓储层 Green（extension）**：实现 `core/captureClient.ts` + `core/pairing.ts`（TypeScript，fetch 注入接缝供 mock）。
- [x] **Step 8. 仓储层 Refactor**。
- [x] **Step 9. 业务逻辑 Red**：`extension/tests/popupState.test.ts`——idle→submitting→success(created/existing 文案+1s 停留)→failed 五原因枚举（unpaired/unreachable/unauthorized/serverError/timeout）全转移+每态 ariaLive 文案 key；typeInference 表匹配（视频域名/文章特征/默认）。记录失败输出。
- [x] **Step 10. 业务逻辑 Green**：实现 `core/popupState.ts` + `core/typeInference.ts`（纯函数）。
- [x] **Step 11. 业务逻辑 Refactor**。
- [x] **Step 12. API/端点 Red（extension 集成形状）**：extractor——静态 HTML fixture 提取命中/空正文 null/3s 超时臂（fake timers）双路径。记录失败输出。
- [x] **Step 13. API/端点 Green**：实现 `content/extractor.ts`（Readability 类+Promise.race 3s guard）。
- [x] **Step 14. 前端 Red+Green（UI 两栈）**：`extension/entrypoints/` popup（320×140 标题/favicon data: 形态+TypeBadge 复刻+Capture；打开即 GET /health 预探三态；aria-live 播报）+options（粘贴配对串→校验→storage 持久；已配对态+重置）+background（右键三入口+按需注入编排）——vitest 对 UI 纯逻辑已覆盖（EC-1..5），UI 本体人验；Swift `SettingsView` 扩展配对区（PairTokenStore 注入：host:port+配对码展示/一键复制 `host:port:token` 单串/重置确认弹层）。组合根：CuratorApp/CaptureServer 接 PairTokenStore。
- [x] **Step 15. 环境收尾+文档与追溯**：双栈门全过——Swift 四门（全量 225+新增全绿 `-enableCodeCoverage YES -resultBundlePath .build/curator-u7.xcresult`、xccov 双口径、swiftformat --lint 0、swiftlint 0 error）+extension 四门（`npm test` 含 --coverage ≥80%、`npm run build`（TS 类型检查）、prettier --check、eslint 0 error）；注释「为什么」（双语言各自惯例——extension 注释英文沿 TS 惯例，关键决策中文沿仓例）；code-summary（文件清单/红绿/全量双栈结果/覆盖率四口径（extension 新文件/Swift u7 增量/两全 target）/体感清单五项/偏差）。

## 故事-步骤追溯

| AC/NFR | 步骤 |
|---|---|
| AC5.1.1（一键收录成功） | Step 6-7、9-10、14 |
| AC5.1.2（不可达失败态） | Step 6-7、9-10、14 |
| AC5.2.1（正文进库可读） | Step 3-4（C2 增补）、12-14（提取） |
| AC5.2.2（提取失败降级） | Step 12-13 |
| NFR2.4/3.6（2s 窗口/提取零阻塞） | Step 6、9、12 |
| NFR6.4（扩展可访问性） | Step 9-10、14（ariaLive） |
| NFR7.10（网络面收敛） | Step 6-7（目的地断言） |
| NFR7.11（pairToken 控制集） | Step 3-4、14（配对区） |

## 留开项吸收对照

| 来源 | 项 | 落点 |
|---|---|---|
| fd R-01（GET /health）| 配对动词 | Step 6-7 |
| fd R-02（2s 超时）| C4 M5 对齐 | Step 6-7 |
| fd R-03（SettingsView 归属）| Swift 顺带 | Step 14 |
| fd R-04（权限闭合）| activeTab+scripting | Step 1 |
| fd R-05/R-06（favicon base64/不发 suggestedType）| 编码与权威 | Step 4、6 |
| fd R-07（popup 预探）| 三态 | Step 14 |
| fd R-08（✓ 1s 停留）| 成功态 | Step 9-10 |
| nfr-req R-01/R-04（NFR6.4 验证/3s fake timers）| | Step 9、12 |
| nfr-req R-03/R-05（favicon data:/coverage 汇总）| | Step 14、15 |
| nfr-design R-01..R-04 | 提取单测/豁免白名单/轮换对齐/Swift 日志卫生 | Step 12、6、4、4 |
| infra R-01/R-02/R-03 | A′ 构建门/gitignore 条目/C4 间接注 | Step 15、1、（已入 infra 文档） |

## 约束提醒

- 既有 225 用例零削弱（NEVER 规则）；extension 新增 npm 依赖仅开发链（wxt/vitest/eslint/prettier/readability 库——运行时依赖 readability 类为 fd 锁定复用方案）；Swift 零新依赖；pbxproj 只经 xcodegen；质量目标不放宽（双栈 80% 目标/lint 0 error）；C4 契约动词冻结（GET /health、POST /capture）。
