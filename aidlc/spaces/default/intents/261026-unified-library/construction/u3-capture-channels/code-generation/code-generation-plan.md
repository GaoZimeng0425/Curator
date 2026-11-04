# Code Generation 计划 — u3-capture-channels

## Summary

- Builds: ImageStore（C3 实现：可解码校验+同卷原子写+收录时同步缩略图 ≤560px+读取面永不抛错+libraryLocation；同一实现符合 u2 `ImageStoring` 写面与 u4 `ImageReading` 只读面）、ChannelDirectoryStore（channel.json 原子写 0600/退出删除/读侧现读，基路径注入）、CaptureServer（NWListener 回环随机端口+token 恒定时间鉴权+POST /capture 转接 C2+GET /health+每请求 5s TaskGroup 硬预算，running|degraded 显式结果）、MultipartParser（部件白名单单遍状态机+未知部件忽略留痕+10MB 流式超限先 413 再断连）、ShareExtension target（ShareSubmission 载荷转换+单次 POST+五路失败态映射+失败 UI 系统控件「打开 Curator」）
- Touches: `project.yml`（ShareExtension app-extension target+两 target entitlements 同 App Group+scheme 挂接，xcodegen 重生成）；`Curator/CaptureChannels/`（五源文件）；`ShareExtension/`（ShareViewController+Info.plist）；组合根 `CuratorApp`/`AppModel`（server start/stop 挂接、`PlaceholderImageReading` 替换为真实现、CaptureService imageStore 注入）；`CuratorTests/` 新五套件 + ServerFixtures/ImageFixtures
- Tests: 约 30-36 个新 XCTest（ImageStoreTests 原子写/回落/读取/白名单；ChannelDirectoryTests 0600/读回/删除/轮换；CaptureServerTests 回环真实起停全响应面+401 字节级一致+5s 两可断言+degraded 注入进程内直调照常；MultipartParserTests 状态机；ShareSubmissionTests 注入接缝五路+映射纯函数+回环 host 断言+零出网符号扫描），TDD 红绿重构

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

> 层映射：「Data model/database」= **图片落盘与目录文件**（ImageStore/ChannelDirectoryStore 文件面）；「Repository」= **MultipartParser 解析适配**；「Business logic」= **CaptureServer 编排**（鉴权/路由/预算/转接）；「API/endpoint」= **C4 HTTP 端点 + C3/C2 端口面**（真实回环 HTTP 往返）；「Frontend behavior」= **ShareExtension 失败态映射与 UI 语义**（映射纯函数+系统控件，u3 有真实扩展 UI 面）。

- [x] **Step 1. 工程骨架**：`project.yml` 增 ShareExtension target（type: app-extension，NSExtension 分享目标）+ 主应用/扩展两 entitlements 声明同一 App Group id + scheme Build 挂接；xcodegen 重生成（**只改 project.yml，不碰 pbxproj**）；新建 `Curator/CaptureChannels/` 与 `ShareExtension/` 目录；验证两 target 可编译。
- [x] **Step 2. Runner 验证**：`xcodebuild test -scheme Curator -only-testing:CuratorTests/CaptureServiceTests`（既有绿，137 全量中抽 U2 侧确认基线）。
- [x] **Step 3. 数据层 Red（图片落盘+目录文件）**：新建 `CuratorTests/ImageStoreTests.swift`（ImageFixtures：最小合法 PNG 字节/损坏字节）与 `CuratorTests/ChannelDirectoryTests.swift`——用例：store 成功件可解码且 original/ 有文件、store 不可解码抛错后目录零新文件（NFR4.5）、缩略图生成失败（损坏图走不了缩略图路径的注入替身）store 仍成功、thumbnailFileURL 回落原图、原图也缺失 → missing（FR7.1）、resolve 永不抛错、suggestedExt 白名单外归一 `.bin`（封闭集 png/jpg/jpeg/gif/webp/heic/heif/tiff/bmp/avif）、libraryLocation 非空；目录：写后 0600、读回字段一致、stop 删除、两次 start token 轮换（基路径注入临时目录——NFR5.2 接缝口径）。记录失败输出。
- [x] **Step 4. 数据层 Green**：实现 `Curator/CaptureChannels/ImageStore.swift`（CGImageSource 校验+`CGImageSourceCreateThumbnailAtIndex` ≤560、同卷 `.tmp-` 临时文件+`replaceItem`、ImageFileRef=UUID+归一扩展名、`ImageResolution` 内部形状+`ImageStoring`/`ImageReading` 符合边适配）+ `Curator/CaptureChannels/ChannelDirectoryStore.swift`（`Data.write(to:options: .atomic)`+0600、Codable {port,token,pid}、delete、基路径注入）。
- [x] **Step 5. 数据层 Refactor**：绿档整理。
- [x] **Step 6. 仓储层 Red（multipart 状态机）**：`CuratorTests/MultipartParserTests.swift`——合法 multipart（payload JSON+image 二进制）解析出 CapturePayload+imageBytes、payload 坏 JSON → .badPayload（400 语义）、未知部件名 → .ignored（不失败、留痕闭包可观察）、payload JSON 内部未知键 body/title/favicon → 暂存字段可读（BR3.10）、image 超 10MB → .tooLarge（413 语义，输入流式喂入）。记录失败输出。
- [x] **Step 7. 仓储层 Green**：实现 `Curator/CaptureChannels/MultipartParser.swift`（单遍状态机：boundary→part 头白名单 payload/image→未知部件跳过计数；image 字节累计超限即返回，不缓存超限体）。
- [x] **Step 8. 仓储层 Refactor**。
- [x] **Step 9. 业务逻辑 Red（CaptureServer 回环全景）**：`CuratorTests/CaptureServerTests.swift`（ServerFixtures：真实起停+注入 mock C2 submitter + 合成 token；URLSession 打回环）——200 created/existing（mock 两态）、401 缺失与错误 token **响应字节级一致**（状态码+正文+Content-Length 全比）、400（坏 JSON 经状态机）、413（超限，且**先收到 413 再连接关闭**——R-03 定序断言）、500（mock submit 抛错）、5s 预算（注入 sleep 慢编排）：**两可断言**——必得 500，条目终态要么不存在要么完整（nfr-design R-01/R-05 语义，不按取消时机断言）、degraded：端口分配器接缝返回已占用端口×重试上限 → `CaptureServerStartResult.degraded`、目录不写、**进程内 C2 直调照常**（NFR5.2）、/health 无 token 401/有 token 200、start→目录联动/stop→删除、正常路径端口为回环随机。记录失败输出。
- [x] **Step 10. 业务逻辑 Green**：实现 `Curator/CaptureChannels/CaptureServer.swift`（`NWListener`+`NWParameters.tcp`+`requiredLocalEndpoint=127.0.0.1:0`、SecRandomCopyBytes 32B token、SHA-256 定长摘要 XOR 累加器常量时间比对、401 同构响应函数、路由 /capture（MultipartParser→C2 submit 单次转接→200/500 映射）与 /health、每请求 Task+5s TaskGroup 竞速、portProvider 注入重试上限、CaptureServerStartResult）。
- [x] **Step 11. 业务逻辑 Refactor**。
- [x] **Step 12. API/端点+扩展 Red（ShareSubmission）**：`CuratorTests/ShareSubmissionTests.swift`——directoryReader/submitter 注入接缝（NFR5.2 口径形状 `submitter: (URL, Data) async throws -> (Data, HTTPURLResponse)`）：nil 目录→appNotRunning、连接拒绝→appNotRunning、超 5s→channelUnreachable、401/400/413/500→serverRejected(status)、成功→captured；**接缝处断言传入 URL host == 127.0.0.1**（NFR7.7 观察点）；载荷转换：URL 项→.url+suggestedType 空、纯文本可解析 URL→.url 否则→.name、图片文件→.imageData 读 bytes、无可用项→invalidItem（不静默丢）；类型预览调共源 CaptureTypeInference 纯函数（target membership 共源文件，仅展示）；失败态映射纯函数（ShareFailureReason→文案 key+动作「打开 Curator」存在性，T7⑥）。记录失败输出。
- [x] **Step 13. Green**：实现 `ShareExtension/ShareSubmission.swift`（NSItemProvider 项遍历+转换+单次 POST URLSession 回环超时 5s）+ `ShareFailureReason.swift`（映射）+ `ShareViewController.swift`（DESIGN v5 ExtensionPopup 视觉语言：标题+类型预览+Capture 按钮提交；成功 ✓ 自动关；失败静态文本+系统按钮「打开 Curator」NSWorkspace 拉起后关扩展——零队列零缓存零重试）。
- [x] **Step 14. 组合根与环境收尾**：`CuratorApp`/`AppModel` 挂接 CaptureServer start/stop（degraded 不阻断启动）、`PlaceholderImageReading` 替换为 ImageStore 真实现（environment 注入）、CaptureService `imageStore` 注入真实现（favicon/图片自此落盘）；**零出网符号扫描**（测试内读 u3 源码断言无 URLSession 出网点——NWListener 监听除外，NFR7.7）；swiftformat --lint / swiftlint 0 error（覆盖 `ShareExtension/`）；全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿（既有 137 + 新增）。
- [x] **Step 15. 文档与追溯**：注释「为什么」；code-summary 含：文件清单、红绿结果、全量结果、覆盖率双口径（u3 新文件 vs 全 target）、**吸收对照**（见下表）、偏差（如 macOS ShareExtension 测试宿主限制导致的替代断言）。

## 故事-步骤追溯

| AC/NFR | 步骤 |
|---|---|
| AC1.4.1/1.4.2/1.4.3（落盘/原件独立/无半成品） | Step 3-4 |
| AC1.5.1（分享菜单按规则收录） | Step 12-13 |
| AC5.1.1/5.1.2（协议端/不可达失败态） | Step 9-13 |
| BR3.1-3.3（原子写/缩略图/读取） | Step 3-4 |
| BR3.4/3.5（生命周期/鉴权） | Step 9-10 |
| BR3.6（400/413/5s/500） | Step 6-10 |
| BR3.7（零业务转接） | Step 10 |
| BR3.8/3.9（失败态/载荷转换） | Step 12-13 |
| BR3.10（扩展字段忽略） | Step 6 |
| NFR2.3/3.4/4.5/4.6/5.2/6.2/7.7/7.8/7.9 | Step 3-14 逐行（infra traceability 表） |

## 留开项吸收对照

| 来源 | 项 | 落点 |
|---|---|---|
| fd R-01 | C4 body/title/favicon 暂存忽略 | Step 6（解析器暂存+留痕） |
| fd R-02/R-03 | 符合形状钉死/running\|degraded | Step 4/10（签名逐字符合） |
| fd R-05 | 413 先回再断 | Step 9（定序断言） |
| nfr-req R-01/R-09/R-10 | 注入接缝/submitter 形状/封闭白名单 | Step 3/12/4 |
| nfr-req R-07/R-08 | T7⑥ 锚点/测试路径注入 | Step 12/3 |
| nfr-design R-01 | 5s 如实语义（两可断言） | Step 9 |
| nfr-design R-03/R-04/R-05 | 413 定序/API 名/取代声明传播 | Step 6/4/9 |
| infra R-01/R-02 | 零出网扫描/套件括注 | Step 14 |

## 约束提醒

- 既有 137 用例零削弱（NEVER 规则）；C2 扩展字段落地前忽略不进编排（BR3.10——C2 增补请求仍开放，owner=u2）；pbxproj/xcscheme 生成物不手编（ALWAYS：只改 project.yml 后重生成）；代码只写工作区；质量目标不放宽；新增依赖零（Network/AppKit/Security 皆系统框架）。
