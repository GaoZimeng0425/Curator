# Code Generation 计划 — u1-library-core

## Summary

- Builds: 五类数据核心（LibraryItem/UserMark 模型 + ItemStore 判重归并与更新语义 + UnifiedQuery 纯函数查询 + searchText 预计算）、最小五类画廊薄 UI 与 Debug 样本注入、Pulse 日志接入
- Touches: `project.yml`（新增 Pulse 依赖后 XcodeGen 重生成）、新建 `.swiftformat`/`.swiftlint.yml`、`Curator/Models/`、`Curator/Stores/ItemStore.swift`、`Curator/Query/UnifiedQuery.swift`、`Curator/Views/ThinGalleryView.swift`、`CuratorTests/` 四个新套件
- Tests: 约 29-33 个新 XCTest（模型 6 / 存储 8 / 查询 8 / 基准 2 / 视图状态 3 / 端口契约 2-4），TDD 红绿重构推进，千条合成数据计时基准钉住 NFR1.1/NFR3.1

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

- [ ] **Step 1. 工程骨架与依赖**：`project.yml` 新增 Pulse（SPM，`Pulse` + `PulseUI` 到 app target；测试 target 不引）；新建 `.swiftformat` 与 `.swiftlint.yml`（空格/缩进交给 SwiftFormat，SwiftLint 默认规则集起步、`disabled_file_avoid` 不设）；跑 `xcodegen generate` 重新生成工程（ALWAYS 规则：配置只经 project.yml）。验证：工程打开可编译。
- [ ] **Step 2. Runner 就绪验证**：跑 `unit-test-instructions.md` 记录的单元级命令（既有套件 filter），确认 runner 可用、20 个既有用例绿——首个 Red 前的硬前置。
- [ ] **Step 3. 数据模型层 Red**：新建 `CuratorTests/LibraryCoreModelTests.swift`（6 用例：五类枚举完备、类型必填矩阵 BR1.3 逐类合法/非法构造、canonicalKey/type/capturedAt/origin 不可变语义、UserMark 弱挂载字段、searchText 预计算字段存在性）；运行命令记录失败输出。
- [ ] **Step 4. 数据模型层 Green**：实现 `Curator/Models/LibraryItem.swift`（`ItemType` 五类枚举、`LibraryItem` @Model、`ItemDraft` 构造输入、不可变字段以 private(set)+断言保护）与 `UserMark` 扩展（canonicalKey 弱挂载字段，若无则并入既有模型）；仅实现至测试通过。
- [ ] **Step 5. 数据模型层 Refactor**：绿档下整理（enum 命名空间、注释「为什么」），全量测试保持绿。
- [ ] **Step 6. 数据访问层 Red**：新建 `CuratorTests/LibraryCoreStoreTests.swift`（8 用例：BR1.1 首收录/upsert 判重归并（同 canonicalKey 重收录合并不重复建）、BR1.4 更新语义（内容字段显式覆盖、tags 并集只增不减、不可变字段忽略写入尝试）、BR3.1 searchText 预计算含 body、千条写入冒烟、错误路径日志旁路不吞错、inMemory 隔离零磁盘副作用）；记录失败输出。
- [ ] **Step 7. 数据访问层 Green**：实现 `Curator/Stores/ItemStore.swift`（单一容器增量加入 LibraryItem——ADR-001，`inMemory` 初始化参数沿用 UserStateStore 模式；upsert/update/snapshot 构建；错误路径接记录器协议）。
- [ ] **Step 8. 数据访问层 Refactor**：绿档重构，保持全量绿。
- [ ] **Step 9. 业务逻辑层 Red**：新建 `CuratorTests/UnifiedQueryTests.swift`（8 用例：五类分区各自正确、BR3.2 纯函数（同输入同输出、不 mutate 输入）、搜索 searchText 匹配大小写归一、类型筛选组合、时间/标题排序、BR3.3 分区切片有界、空集与边界）；记录失败输出。
- [ ] **Step 10. 业务逻辑层 Green**：实现 `Curator/Query/UnifiedQuery.swift`（enum 命名空间 + static 纯函数，值类型切片输出）。
- [ ] **Step 11. 业务逻辑层 Refactor**：绿档重构 + 千条合成数据基准就位。
- [ ] **Step 12. 性能基准（随业务逻辑层）**：`CuratorTests` 内 `LibraryCoreBenchmarkTests.swift`（2 用例：NFR1.1 千条代表性查询组合计时上限断言、NFR3.1 分区/切片级取数耗时上限断言；合成数据 Builder 生成，阈值宽松防抖动）。
- [ ] **Step 13. API/端口层 Red**：端口契约测试（2-4 用例：契约 C1 `LibraryCorePort` 协议形状——write/query/marks 方法签名；ItemStore/UnifiedQuery 经端口可达成核心操作；`CaptureSubmitting` 预留接口存在且本单元不实现网络侧）；记录失败输出。
- [ ] **Step 14. API/端口层 Green**：定义 `Curator/Ports/LibraryCorePort.swift` 协议并让 ItemStore 实现；仅至测试通过。
- [ ] **Step 15. 前端行为 Red**：新建 `CuratorTests/ThinGalleryModelTests.swift`（3 用例：搜索词变更→查询结果更新、类型筛选状态→分区切换、Debug 样本注入→五类各一条可见）——针对可测视图状态（@Observable 小模型），不对 View 本体做快照测试；记录失败输出。
- [ ] **Step 16. 前端行为 Green**：实现 `Curator/Views/ThinGalleryView.swift` + 其 @Observable 视图状态模型（最简 SwiftUI：五类网格 + 搜索框 + 摘要弹层，`data-testid` 语义标签用 `accessibilityIdentifier`；Debug 菜单加「注入五类样本」与「Pulse 日志」入口——W4）。
- [ ] **Step 17. 前端行为 Refactor**：绿档重构；薄 UI 保持最简（不做设计还原，U4 替换）。
- [ ] **Step 18. 环境与构建配置收尾**：PulseLogger 接入 ItemStore 错误路径（`Curator/Support/PulseLog.swift` 记录器协议实现 + PulseUI Debug 入口挂接）；`swiftformat --lint` 与 `swiftlint`（0 error）过；全量验证命令 `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿。
- [ ] **Step 19. 文档与追溯**：中文注释只写「为什么」；写 `code-summary.md`、`source-manifest.json`、`traceability.json`。

## 故事-步骤追溯

| AC / 规则 | 步骤 |
|---|---|
| AC1.3.1（重收录不重复建） | Step 6-8 |
| AC2.1.1-2.1.3（五类分区浏览） | Step 9-11、15-17 |
| AC3.1.1/AC3.1.2（五类模型与判重存储） | Step 3-5、6-8 |
| AC3.2.1/AC3.2.2（搜索/筛选/排序） | Step 9-11 |
| AC3.3.1/AC3.3.2（薄 UI 展示与搜索） | Step 15-17 |
| BR1.1-BR1.5 / BR2.1-2.2 / BR3.1-3.3 | Step 3-11（详见各步骤括注） |
| NFR1.1 / NFR3.1（性能基准） | Step 12 |
| NFR7.1/NFR7.2（零网络、本地预计算） | Step 4、7（无网络 import；searchText 本地） |
| W4（Debug 五类样本） | Step 16 |
| 契约 C1（library core port） | Step 13-14 |

## 约束提醒

- 代码只写工作区根目录，绝不进 record 目录；Brownfield 原地修改不建副本。
- 既有 20 用例保持绿（NEVER 规则）；测试零磁盘副作用（inMemory）。
- 质量目标（80% 覆盖率硬门槛、基准阈值）是输入不是建议——达不到就上报缺口，不放宽。
