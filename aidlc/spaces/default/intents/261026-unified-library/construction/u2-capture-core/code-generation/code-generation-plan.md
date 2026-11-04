# Code Generation 计划 — u2-capture-core

## Summary

- Builds: 收录编排核心——CaptureTypeInference 类型识别纯函数、MetadataFetcher（会话工厂：两 GET/两层超时/字节封顶/og:meta 提取）、CaptureService 编排（find 判重→抓取→upsert 恰一次+补抓）、C2 端口面（created/existing/degradedMetadata 定稿并调整 U1 预留类型）
- Touches: `Curator/Models/`（U1 预留 CaptureOutcome 形状调整）、新建 `Curator/Capture/`（CaptureService/MetadataFetcher/CaptureTypeInference/C2 端口）、`CuratorTests/` 四个新套件；`project.yml` 无新依赖（仅新文件后 xcodegen 重生成）
- Tests: 约 24-26 个新 XCTest（识别 5-6 / 抓取 6-8 / 编排 7-8 / 端口契约 3），TDD 红绿重构，mock session 零真出网，超时/字节断言钉住两层上界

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

> 层映射说明：U2 无自有存储（数据访问全经 C1 端口）且无 UI 面（面板属 U4）——「Data model/database」与「Frontend behavior」两层对本单元不适用（按 Testing Contract 允许「omitting genuinely inapplicable layers」）；Repository 层映射为 **C1 端口消费面**（判重/落库经端口），API 层映射为 **C2 端口面**。

- [ ] **Step 1. 工程骨架**：新建 `Curator/Capture/` 目录（本单元全部新源码）；无新依赖无 project.yml 包变更，新文件后 `xcodegen generate` 重生成。验证：工程可编译。
- [ ] **Step 2. Runner 就绪验证**：`xcodebuild test -scheme Curator -only-testing:CuratorTests/LibraryCoreStoreTests`（既有套件绿，runner 可用）——首个 Red 前置。
- [ ] **Step 3. 业务逻辑层 Red**：新建 `CuratorTests/CaptureTypeInferenceTests.swift`（5-6 用例：suggestedType 优先、视频域名清单命中→videoLink、普通 URL→article、imageData→designImage、name→techStack、清单外视频站点兜底 article）；记录失败输出。
- [ ] **Step 4. 业务逻辑层 Green**：实现 `Curator/Capture/CaptureTypeInference.swift`（enum + static 纯函数；视频域名清单常量表）。
- [ ] **Step 5. 业务逻辑层 Refactor**：绿档整理；全量既有 51 用例保持绿。
- [ ] **Step 6. I/O 层（抓取）Red**：新建 `CuratorTests/MetadataFetcherTests.swift`（6-8 用例：恰两个原始 GET 且方法 GET-only、请求级 2s+资源级 4s 两层超时配置断言、HTML 8MB/favicon 1MB 字节超限降级、og:title/og:site_name 提取、`<title>` 兜底、favicon 独立失败不阻断、重定向跳转链计同一请求）——全部 URLProtocol stub mock session，零真出网；记录失败输出。
- [ ] **Step 7. I/O 层 Green**：实现 `Curator/Capture/MetadataFetcher.swift`（会话工厂集中策略：两层超时、字节流式封顶、head 区字符串级提取；**超时口径按 nfr-design 评审 R-01 修正：单 GET 硬上界 4s，fetch 步骤最坏 ≈8s**）。
- [ ] **Step 8. I/O 层 Refactor**：绿档重构。
- [ ] **Step 9. 端口契约层 Red**：新建 `CuratorTests/CapturePortTests.swift`（3 用例：C2 `CaptureOutcome` 为 `created/existing` 两 case 且降级标志统一命名 **`degradedMetadata`**（R-02 吸收：与契约 C2 冻结名一致）、`CaptureSubmitting.submit` 协议存在且 CaptureService 实现、U1 预留的 `item+isExisting` 形状调整为两 case 且既有 U1 测试同步更新）；记录失败输出。
- [ ] **Step 10. 端口契约层 Green**：调整 `Curator/Ports/LibraryCorePort.swift` 的预留类型（degradedMetadata 定稿）并新建 `Curator/Capture/CapturePayload.swift`（C2 输入形状）。
- [ ] **Step 11. 编排层 Red**：新建 `CuratorTests/CaptureServiceTests.swift`（7-8 用例：W1 编排顺序（识别→find 判重→抓取→upsert 恰一次）、url 判重命中返 existing 零网络、name 同名判重（U1 BR1.2 合成 key）、抓取成功带 title/sourceSite 入库、失败降级裸链接 degradedMetadata=true、favicon 失败独立降级条目照常、W2 补抓成功经 upsert 归并更新/失败条目不变、C1 端口异常上抛+记录器留痕、imageData 挂点报错不产半成品）——C1 端口 inMemory 实现 + fetch 闭包注入；记录失败输出。
- [ ] **Step 12. 编排层 Green**：实现 `Curator/Capture/CaptureService.swift`（@Observable 编排器；依赖注入 C1 端口+MetadataFetcher+记录器协议（U1 PulseLog 模式）+C3 挂点协议）。
- [ ] **Step 13. 编排层 Refactor**：绿档重构；全量（既有 51+新增）绿。
- [ ] **Step 14. 环境与构建配置收尾**：`swiftformat --lint` 与 `swiftlint`（0 error）过；全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿。
- [ ] **Step 15. 文档与追溯**：注释只写「为什么」；返回总结列创建/修改文件清单、红绿结果、覆盖率双口径（全 target / U2 新增文件——硬门槛适用口径按 cicd 留开项在 build-and-test 定夺）、偏差。

## 故事-步骤追溯

| AC / 规则 | 步骤 |
|---|---|
| AC1.1.2（类型预填可改） | Step 3-5 |
| AC1.2.1/1.2.2（抓取成功/降级裸链接） | Step 6-8、11-13 |
| AC1.2.3（手动补抓） | Step 11-13（W2） |
| AC1.3.1（判重跳转） | Step 11-13（find 判重） |
| AC1.4.3（图片报错无半成品） | Step 11-13（挂点） |
| AC1.6.1（techStack 手建） | Step 11-13（name 来源） |
| BR2.1-BR2.7 | Step 3-13（详见括注） |
| NFR2/NFR5/NFR7.3/NFR7.4 | Step 6-8（会话工厂）、11-13（降级矩阵） |
| 契约 C2（created/existing/degradedMetadata） | Step 9-10（R-02 吸收） |
| nfr-design R-01（≈8s 口径） | Step 7（注释与断言口径） |

## 约束提醒

- 代码只写工作区根目录；既有 51 用例零削弱；测试零真出网（mock session 钉死）；质量目标不放宽。
