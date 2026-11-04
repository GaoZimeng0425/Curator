# Code Generation 计划 — u5-design-gallery

## Summary

- Builds: MasonryLayout（纯函数：列数/列宽 220-280pt 自适应+贪心最短列分配+**列归属冻结**+未知比例 4:3 默认）、BatchTagging（mergedTags 解析/并集/归一纯函数）、BatchTagRunner（三态集合状态机：completed/failed/pending+停止位+重试=failed∪中止后 pending+Pulse 留痕）、OverlaySequence（快照邻居纯函数）、DesignGalleryModel（@Observable：分区快照/selection 跨滚动保持/浮层态）、视图五件（DesignMasonryGrid 懒列布局/DesignImageCard 缩略主体+34pt caption/DesignSelectionBar 底部操作条/LargeImageOverlay 原图渐进+←→）、GallerySceneView designImage 分支挂点替换
- Touches: `Curator/Views/Gallery/DesignGallery/`（新目录：纯函数内核+Model+视图，全部在既有主应用 target 源码树内——**零 project.yml 改动、零新 target、零新依赖**）；`Curator/Views/Gallery/GallerySceneView.swift`（挂点替换）；`CuratorUITests/GalleryAccessibilityAuditTests.swift`（瀑布流面 audit 扩展）；`CuratorTests/` 新四套件
- Tests: 约 28-36 个新 XCTest（MasonryLayoutTests 列数档位/贪心/冻结/千条计时；BatchTaggingTests 解析并集归一+Runner 三态/中止/重试集合/留痕断言；OverlaySequenceTests 邻居端点 n 总数；DesignGalleryModelTests 快照进入/选区保持/切区清空/浮层态），TDD 红绿重构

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

> 层映射：「Data model/database」= **MasonryLayout 布局数据面**（列数/分列/冻结——瀑布流的数据形状决策）；「Repository」= **BatchTagging 解析适配 + OverlaySequence**（输入解析与序列派生纯函数）；「Business logic」= **BatchTagRunner 三态状态机编排**（C1 upsert 逐项写+失败留痕+中止/重试语义）；「API/endpoint」= **C1/C3 端口消费面**（真实 inMemory 容器集成：find→merge→upsert 全链 + C3 只读三方法消费）；「Frontend behavior」= **DesignGalleryModel 与视图层**（快照/选区/浮层态+挂点替换+audit 扩展）。

- [x] **Step 1. 工程骨架**：新建 `Curator/Views/Gallery/DesignGallery/` 目录（全部新源文件进既有主应用 target 源码树——**零 project.yml 改动、零新 target、零新依赖**，无 xcodegen 重生成需要；若实现中发现需动构建配置，回到本计划修订）；验证编译。
- [x] **Step 2. Runner 验证**：`xcodebuild test -scheme Curator -only-testing:CuratorTests/GalleryModelTests`（既有绿，确认基线）。
- [x] **Step 3. 数据层 Red（MasonryLayout）**：新建 `CuratorTests/MasonryLayoutTests.swift`——列数档位（可用宽度→列数取整、列宽夹 220-280pt、窄宽单列）、贪心最短列分配（固定高度集验证列均衡）、**冻结语义**（一次分列后修正某项比例→列归属不变、仅该项高度变化；列数变化/条目集变化才全量重算）、未知比例 4:3 默认、千条分列计时断言（O(n) 上界）。记录失败输出。
- [x] **Step 4. 数据层 Green**：实现 `Curator/Views/Gallery/DesignGallery/MasonryLayout.swift`（enum 命名空间纯函数：columns/assign/冻结策略）。
- [x] **Step 5. 数据层 Refactor**：绿档整理。
- [x] **Step 6. 仓储层 Red（BatchTagging 解析 + OverlaySequence）**：`CuratorTests/BatchTaggingTests.swift`（mergedTags：逗号分隔解析/空白清洗/与既有 tags 并集去重——归一化沿 LibraryItem.normalizedTags 惯例/空输入空产出）与 `CuratorTests/OverlaySequenceTests.swift`（前驱后继邻居/序列端点 nil/n 总数/快照序列在传入后不变）。记录失败输出。
- [x] **Step 7. 仓储层 Green**：实现 `BatchTagging.swift` + `OverlaySequence.swift`（均纯函数）。
- [x] **Step 8. 仓储层 Refactor**。
- [x] **Step 9. 业务逻辑 Red（BatchTagRunner 三态状态机）**：`CuratorTests/BatchTagRunnerTests.swift`（注入 find/upsert 闭包接缝 + Pulse logger 替身）——全成功（completed=pending 全集/failed 空）、部分失败（failed 集合+**留痕断言**：失败必经记录器）、重试集合=failed∪Esc 中止后 pending（NFR4.7 逐字）、停止位（执行中 Esc→不再取新项、在途当项跑完落态）、逐项写前读最新（find(key) 取 tags 为合并基线——不基于进入快照）。记录失败输出。
- [x] **Step 10. 业务逻辑 Green**：实现 `BatchTagRunner.swift`（三态集合+停止位+串行 MainActor 编排）。
- [x] **Step 11. 业务逻辑 Refactor**。
- [x] **Step 12. API/端口面 Red（真实容器集成）**：`CuratorTests/DesignGalleryPortTests.swift`——真实 inMemory ItemStore（既有 GalleryTestSupport 惯例）：批量打标签全链（N 项不同既有 tags→逐项 find→mergedTags→upsert→回读断言并集且其他字段不动）；C3 只读消费（ImageStore 真实现临时目录：thumbnailFileURL/resolve/libraryLocation 三方法经 DesignGallery 读取面调用形状）。记录失败输出。
- [x] **Step 13. API/端口面 Green**：接线层面（Runner 的生产 find/upsert 接 C1 端口闭包；Model 的图片读取经 environment imageReader——组合根已注入真实现零改动）。
- [x] **Step 14. 前端 Red+Green（Model+视图+挂点+audit）**：`CuratorTests/DesignGalleryModelTests.swift`（分区快照进入、selection 跨滚动/回收保持、切分区清空、浮层快照序列与 index/Esc 返回语义）Red→实现 `DesignGalleryModel.swift` + 视图四件（DesignMasonryGrid 按列懒布局/DesignImageCard KFImage fileURL 缩略+4:3 占位+34pt caption+琥珀描边与勾选角标双通道/DesignSelectionBar 计数+输入+清除+失败内联/LargeImageOverlay 缩略先行原图替换+←→+Esc）→ `GallerySceneView.swift` designImage 分支挂点替换 → `CuratorUITests/GalleryAccessibilityAuditTests.swift` 瀑布流面 audit 用例扩展（NFR6.3 自动层）。组合根零改动（经既有 environment 注入面）。
- [x] **Step 15. 环境收尾+文档与追溯**：四门（全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` 既有 185+新增全绿、覆盖率双口径、swiftformat --lint 0、swiftlint 0 error）；注释「为什么」；code-summary（文件清单/红绿结果/全量结果/覆盖率双口径/体感验收呈报项/偏差）。

## 故事-步骤追溯

| AC/NFR | 步骤 |
|---|---|
| AC2.2.1（瀑布流呈现） | Step 3-4、14 |
| AC2.2.2（多选批量打标签） | Step 6-7、9-10、14 |
| AC2.2.3（大图浮层切换） | Step 6-7、14 |
| AC2.2.4（滚动流畅渐进加载） | Step 3-4、14 |
| NFR3.5（60fps 双层验证） | Step 3（千条计时+冻结断言）、15（体感呈报） |
| NFR4.7（部分失败可呈现可重试） | Step 9-10 |
| NFR6.3（可访问性基线） | Step 14（audit+双通道+键盘） |

## 留开项吸收对照

| 来源 | 项 | 落点 |
|---|---|---|
| fd R-01（冻结策略）/R-04（例外依据 W3 裁决） | 列归属冻结语义/Model 持快照依据 | Step 3-4（冻结断言）/Step 14（Model 注释引用 W3 裁决） |
| fd R-02（写前读最新基线）/R-03（执行中 Esc=中止） | 合并基线与中止语义 | Step 9（逐项 find 基线+停止位断言） |
| fd R-05（挂点术语） | 「u4 挂点」统一表述 | Step 14（GallerySceneView 替换点） |
| nfr-req R-01（重试=未完成项对齐） | NFR4.7 重试语义 | Step 9（重试集合断言） |
| nfr-design R-03（比例来源=解码结果/首帧 4:3） | 占位高度策略 | Step 4（默认 4:3）+Step 14（KFImage 尺寸回调修正） |
| nfr-design R-04（upsert 命中 appendTags 并集） | C1 接缝钉字 | Step 12（真实容器并集回读断言） |

## 约束提醒

- 既有 185 用例零削弱（NEVER 规则）；零新依赖（KFImage/Pulse/C1/C3 全既有）；零 project.yml 改动（全在既有源码树；如需动构建配置先回计划修订）；代码只写工作区；质量目标不放宽（80% 覆盖率目标/lint 0 error）；视图层不做快照测试（项目惯例——Model 与纯函数承载可测决策）。
