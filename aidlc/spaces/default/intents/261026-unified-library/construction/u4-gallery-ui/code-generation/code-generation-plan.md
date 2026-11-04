# Code Generation 计划 — u4-gallery-ui

## Summary

- Builds: 完整 v5 画廊——GalleryModel（分区/搜索/筛选/排序派生）、侧栏（五类+全部/最近+高频标签组）、工具栏（搜索/FilterBar/排序/「+」）、惰性卡片网格+TypeBadge、详情浮层四变体（含 TechComboEditor/MarkBar）、CapturePanel（⌘⇧C/拖拽/技术栈变体/结果呈现）、三态、收件箱退役执行（视图+测试按语义拆分）
- Touches: 新建 `Curator/Views/Gallery/`（侧栏/工具栏/网格/详情）、`Curator/Views/Capture/`（面板）、`Curator/Hotkey/`（Carbon 热键）、`Curator/Views/GalleryModel.swift`；改造 `CuratorApp.swift`（主场景切换 v5、退役收件箱入口）；删除 `InboxView` 等收件箱视图；`CuratorTests/` 新套件 + 既有套件的收件箱断言拆分
- Tests: 约 30-36 个新 XCTest（Model 派生计时 4 / 面板状态机 6 / 视图状态与退役 8 / accessibility audit 3 / 组件模型 8-10 / 三态 3），TDD 红绿重构；快照测试不做（体感项手动清单）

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

> 层映射：U4 无自有存储与网络——「Data model/database」与「Repository」不适用（数据经 C1 端口消费，Testing Contract 允许省略不适层）；「Business logic」= **GalleryModel/CapturePanelModel 派生与状态机**；「API/endpoint」= **端口注入位**（C1 已有端口 + C2 submit 已有 + 挂起接缝的注入协议）；「Frontend behavior」= **视图层**（组件+audit）。

- [ ] **Step 1. 工程骨架**：新建 `Curator/Views/Gallery/`、`Curator/Views/Capture/`、`Curator/Hotkey/` 目录；xcodegen 重生成；无新依赖。验证可编译。
- [ ] **Step 2. Runner 验证**：`xcodebuild test -scheme Curator -only-testing:CuratorTests/UnifiedQueryTests`（既有绿）。
- [ ] **Step 3. 业务逻辑 Red（GalleryModel）**：新建 `CuratorTests/GalleryModelTests.swift`（8-10 用例：分区切换派生、搜索词变更防抖后派生、四维筛选交集、排序切换、标签点选跨类、高频标签 top12、空输入清搜索、派生计时 2 例 <200ms/<100ms 千条样本）；记录失败输出。
- [ ] **Step 4. 业务逻辑 Green**：实现 `Curator/Views/Gallery/GalleryModel.swift`（@Observable；经 U1 纯函数查询派生，不持结果；防抖 50ms；tagCounts/topTags 调用按 **C1 增补挂起接缝→注入协议位**设计）。
- [ ] **Step 5. 业务逻辑 Refactor**：绿档整理。
- [ ] **Step 6. 业务逻辑 Red（CapturePanelModel）**：新建 `CuratorTests/CapturePanelModelTests.swift`（6 用例：输入→识别类型预填（injection 位）、类型可改、技术栈变体展开态、提交中/结果态（created/existing/degradedMetadata 三呈现分支）、Esc 零产出、提交流程经 C2 submit 桩）；记录失败输出。
- [ ] **Step 7. 业务逻辑 Green**：实现 `Curator/Views/Capture/CapturePanelModel.swift`（状态机：idle→composing→submitting→result；类型识别经 **inference 注入位**——挂起接缝 R-07 的注入协议，u2 增补落地前本地实现仅用于面板预填、不复制视频域名清单而是经闭包注入默认值）。
- [ ] **Step 8. API/端口注入位 Red**：新建 `CuratorTests/GalleryPortInjectionTests.swift`（3-4 用例：C2 refetch 注入协议存在且面板/详情可调用、C3 只读面注入协议（resolve/thumbnail/libraryLocation）存在且 ThumbnailLoader/访达入口经其取数、tagCounts 注入协议、协议默认实现返回占位不崩）；记录失败输出。
- [ ] **Step 9. API/端口注入位 Green**：新建 `Curator/Views/Gallery/GallerySeams.swift`（三个注入协议 + 占位默认实现；挂起接缝的授权增补落地后由 owner 单元接线——本步骤含 functional-design 留开项 R-02/R-07/R-08 的落地设计）。
- [ ] **Step 10. 前端行为 Red（视图组件与退役）**：新建 `CuratorTests/GalleryViewBehaviorTests.swift`（8-10 用例：三态各分支、缺图占位经 C3 占位实现、超长截断、TypeBadge 类型色双值深浅、退役后侧栏无收件箱分区、⌘1-4 详情聚焦设状态、DetailOverlay 变体路由四类、TechComboEditor 增删经 C1 upsert 桩、MarkBar 经 mark 桩）；记录失败输出。
- [ ] **Step 11. 前端行为 Green（视图层）**：实现 `SidebarPartitionBar/Toolbar(+AddEntryButton)/FilterBar/GalleryGrid/ItemCard/TypeBadge/DetailOverlay(+TechComboEditor+MarkBar)/CapturePanel 视图/TriStateView/DropDestination`（SwiftUI；KFImage(fileURL) 缩略经注入位；accessibilityIdentifier 全量）。
- [ ] **Step 12. 前端行为 Green（退役执行）**：删除收件箱视图/命令/入口；**既有测试按语义拆分**——浏览快照语义断言（testInboxVisitListKeepsReadItems 等）随视图退役删除并在退役清单记录（ADR-005/Q1=A 裁决）；状态标记断言保留（US2.4 沿用）；`CuratorApp.swift` 主场景切 v5 画廊。
- [ ] **Step 13. 前端行为 Refactor + a11y audit Red→Green**：新建 `CuratorTests/GalleryAccessibilityAuditTests.swift`（3 用例：主场景/详情浮层/收录面板 performAccessibilityAudit）；修 audit 报出的问题至绿。（偏差：macOS XCTest 无 performAccessibilityAudit——自动层改为 AccessibilityAuditLite 标签/命中区走查，UI 测试束承载）
- [ ] **Step 14. Carbon 热键**：`Curator/Hotkey/GlobalHotkeyCenter.swift`（RegisterEventHotKey ⌘⇧C；UserDefaults 可改）；接线+300ms Model 就绪断言（并入 GalleryModelTests 或独立）。（落在 `CuratorTests/HotkeyCenterTests.swift` 4 用例）
- [ ] **Step 15. 环境与构建配置收尾**：swiftformat --lint / swiftlint 0 error 过；全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿；**体感验收清单准备**（Debug 菜单千条样本入口确认可用——U1 已有）。（新增 `CuratorUITests` UI 测试 target 经 project.yml；千条样本入口为本单元新增 `SampleLibrary.stressDrafts`）
- [ ] **Step 16. 文档与追溯**：注释「为什么」；返回总结含：文件清单、红绿结果、全量结果、覆盖率双口径、**退役清单逐条记录**（删了哪些测试/断言、理由 ADR-005）、挂起接缝注入位清单、偏差。

## 故事-步骤追溯

| AC | 步骤 |
|---|---|
| AC2.1.1-2.1.3（分区/视图/筛选一致） | Step 3-5、10-11 |
| AC2.3.1/2.3.2（TECH COMBO） | Step 10-11 |
| AC2.4.1/2.4.2（通用标注） | Step 10-11 |
| AC2.5.1-2.5.3（三态/缺图/截断） | Step 10-11 |
| AC2.6.1/2.6.2（TypeBadge/双值色） | Step 10-11 |
| AC3.1.1/3.1.2、AC3.2.1/3.2.2（搜索/筛选） | Step 3-5、10-11 |
| AC3.3.1/3.3.2（跨类标签/top12） | Step 3-5（注入位） |
| AC1.1.1-1.1.4（面板） | Step 6-7、10-11、14 |
| AC1.2.2/1.2.3（降级提示/补抓） | Step 6-7（结果态）、8-9（refetch 注入位） |
| AC1.3.1（existing 跳转） | Step 6-7 |
| AC1.4.1/1.4.3（投放） | Step 10-11 |
| AC1.5.2（「+」） | Step 10-11 |
| AC1.6.1/1.6.2（技术栈变体） | Step 6-7、10-11 |
| AC4.3.1-4.3.4（收件箱退役） | Step 12 |
| NFR1.2/2.1/3.3（计时断言） | Step 3-4、14 |
| NFR6.1（audit） | Step 13 |
| NFR7.5/7.6（零网络/零求值） | Step 10-11（呈现）+ 8-9（注入位） |

## 留开项吸收对照

| 来源 | 项 | 落点 |
|---|---|---|
| fd R-04/R-07/R-08（update 残留/inference 缝/tagCounts 缝） | 注入位协议设计 | Step 8-9 |
| fd R-09（AC1.4.2） | 缩略图占位用例（C3 占位实现下验证） | Step 10 |
| fd R-10（占位期设计图点击） | 点击开详情浮层图片变体（大图浮层随 U5，占位期 DetailOverlay 图片字段呈现） | Step 11 |
| fd R-11（表格截断） | 文档结构已修（无需代码） | — |
| infra R-02（记录器锚） | 沿 U1 记录器协议（本单元 T6） | Step 11 |

## 约束提醒

- 既有用例零削弱（退役清单内的删除有 ADR-005 裁决依据并逐条记录）；测试零真出网；代码只写工作区；质量目标不放宽。
