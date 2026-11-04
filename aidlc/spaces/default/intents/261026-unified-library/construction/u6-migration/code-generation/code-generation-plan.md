# Code Generation 计划 — u6-migration

## Summary

- Builds: MigrationRunner（检测即迁+MigrationState 闭环+幂等重试+接受残余差异出口）、LegacyReportSource（DailyReportParser 退役封装只读）、LegacyStoreReader（可失败只读打开旧库，不继承 fatalError）、ItemDraftSource 注入位（C1 draft 增补，key 推导唯一入口）、MigrationReport JSON 落盘、报告通道退役执行（DirectoryWatcher 挂载与设置项移除）、首启卡状态面（U4 呈现对接）
- Touches: 新建 `Curator/Migration/`（五源文件）+ `CuratorTests/MigrationRunnerTests.swift`（含 LegacyFixtures 合成旧库构造器）；改造 `CuratorApp.swift`（首启挂接+退役 DirectoryWatcher）；`SettingsView.swift`（移除报告根目录段）；既有 `UserStateStore`/`LibraryStore` 只读消费不动
- Tests: 约 18-22 个新 XCTest（全景十项：归并前后一致/孤儿保留/状态矩阵/损坏 md/哈希不变/幂等/完成标记/中断续跑/接受残余/可失败打开 + 退役零重扫 + key 一致性 + 零网络 import 扫描），TDD 红绿重构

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

> 层映射：U6 无自有 UI/网络——「Frontend behavior」不适用（首启卡呈现归 U4，本单元只出卡状态面）；「Data model/database」= **LegacyFixtures 合成旧库构造 + MigrationState/报告落盘**；「Repository」= **两只读源适配器**（md/旧库）；「Business logic」= **MigrationRunner 编排**；「API/endpoint」= **ItemDraftSource 注入位 + C1 端口消费**。

- [x] **Step 1. 工程骨架**：新建 `Curator/Migration/` 目录；xcodegen 重生成；无新依赖。验证可编译。
- [x] **Step 2. Runner 验证**：`xcodebuild test -scheme Curator -only-testing:CuratorTests/LibraryCoreStoreTests`（既有绿）。
- [x] **Step 3. 数据层 Red（合成旧库+状态）**：新建 `CuratorTests/MigrationRunnerTests.swift` 与 LegacyFixtures（enum+static：归并样本——同 URL 跨文件、孤儿 mark、四状态分布矩阵、损坏 md、空库；临时目录构造 md 样本、inMemory 旧 UserMark 集）；首批用例：MigrationState 标记闭环（passed 写标记后 detect 不再触发）、可失败打开（损坏旧库文件→清单行不崩溃）。记录失败输出。
- [x] **Step 4. 数据层 Green**：实现 `Curator/Migration/MigrationState.swift`（UserDefaults 键 migration.completed.v1）+ `Curator/Migration/LegacyStoreReader.swift`（init?(url:) 可失败只读打开；**不沿用 UserStateStore 的 fatalError init**——nfr-req R-01 落地）+ `MigrationReport.swift` 值对象与 JSON 落盘（fd R-10/nfr-design R-01 吸收：路径 Application Support/MigrationReport.json、UTF-8、passed 或接受残余确认时写入、永久保留）。
- [x] **Step 5. 数据层 Refactor**：绿档整理。
- [x] **Step 6. 仓储层 Red（两源适配器）**：用例：LegacyReportSource 全量解析（md 只读、损坏文件跳过入清单 detail 注明）、LegacyStoreReader 逐条读取与读取中途失败映射清单行（fd R-09/nfr-design R-02 吸收：**统一名 LegacyStoreReader 即 LegacyStateSource 的落地**，实体注释标注）。记录失败输出。
- [x] **Step 7. 仓储层 Green**：实现 `Curator/Migration/LegacyReportSource.swift`（调既有 DailyReportParser，只调用不修改；临时目录 md 样本）。
- [x] **Step 8. 仓储层 Refactor**。
- [x] **Step 9. 业务逻辑 Red（MigrationRunner 编排全景）**：用例八项——归并样本迁移前后结果一致（AC4.1.4）、孤儿保留不挂载不阻断 passed、状态矩阵 100% 比对通过、md 哈希迁移前后不变、幂等重跑条目数不变、中断（未写标记）重启续跑、**R-08 落地**：比对口径限 origin=report 条目与迁移挂载状态（差异期用户新增条目不污染校验）+「接受残余差异」用户显式确认后写 completed 清单留档、损坏 md 跳过清单。记录失败输出。
- [x] **Step 10. 业务逻辑 Green**：实现 `Curator/Migration/MigrationRunner.swift`（检测即迁 Q1=A；md 先行 Q2=A；BaselineCounts 本地归并预演；ItemDraftSource 注入位调用）。
- [x] **Step 11. 业务逻辑 Refactor**。
- [x] **Step 12. API/注入位 Red→Green**：用例：ItemDraftSource 注入协议存在+临时实现与 U1 URLNormalizer key 一致性断言（fd R-09 吸收：签名统一为 draft(url:)/draft(name:) 两方法形，字段集=ItemDraft 既有形状）+ 迁移器零网络 import 扫描断言（infra R-01 吸收：测试内读源码文件断言无网络框架 import）。实现 `Curator/Migration/ItemDraftSource.swift`（协议+临时实现调 URLNormalizer——与 U1 同一语义零复制；C1 增补落地后接线）。
- [x] **Step 13. 退役执行 Red→Green**：用例：退役后向旧目录写 md 断言零重扫零条目变化（AC4.2.1）；实现——移除 CuratorApp 的 DirectoryWatcher 挂载、SettingsView 报告根目录段（AC4.2.2，归档只读保留）；首启挂接 MigrationRunner.detect（组合根）+ 卡状态面对接（U4 MigrationFirstRunCard 契约）。
- [x] **Step 14. 环境与构建配置收尾**：swiftformat --lint / swiftlint 0 error 过；全量 `xcodebuild test -scheme Curator -enableCodeCoverage YES` 全绿（既有 116 + 新增）。
- [x] **Step 15. 文档与追溯**：注释「为什么」；返回总结含：文件清单、红绿结果、全量结果、覆盖率双口径、**九条留开项吸收对照**（fd R-08/R-09/R-10、nfr-req R-01/R-02、nfr-design R-01/R-02/R-03、infra R-01/R-02——infra R-02 的 nfr-req R-02 子号锚点属文档修订随本 Bolt 顺手落 security-requirements）、偏差。

## 故事-步骤追溯

| AC | 步骤 |
|---|---|
| AC4.1.1（检测即迁+分区可见） | Step 9-10、13 |
| AC4.1.2（校验/清单/重试） | Step 9-10（含接受残余出口） |
| AC4.1.3（md 只读） | Step 9（哈希断言） |
| AC4.1.4（归并不变） | Step 9-10 |
| AC4.2.1（零监听零重扫） | Step 13 |
| AC4.2.2（设置项移除） | Step 13 |
| NFR4.1-4.4 | Step 3-12 全景 |
| BR6.1-6.7/6.1a/6.3a | Step 3-13 逐条 |

## 留开项吸收对照

| 来源 | 项 | 落点 |
|---|---|---|
| fd R-08 | 比对口径 origin=report + 接受残余出口 | Step 9-10 |
| fd R-09 | draft 签名两方法形+字段集+关系 | Step 12 |
| fd R-10 | 报告落盘载体 | Step 4 |
| nfr-req R-01 | 可失败只读封装 | Step 3-4 |
| nfr-req R-02 | NFR5.1/6.1/7.1 子号锚点（文档修订） | Step 15（随 Bolt 文档顺手落） |
| nfr-design R-01 | 载体写实 | Step 4 |
| nfr-design R-02 | 双名并一 | Step 6 |
| nfr-design R-03 | NFR6 委托 U4 注明 | Step 13（卡契约注释） |
| infra R-01/R-02 | 零网络断言承载/挂钩清单补全 | Step 12 / 本计划对照表 |

## 约束提醒

- 既有 116 用例零削弱；原始 md 与旧库只读（测试临时目录样本，零真数据）；代码只写工作区；质量目标不放宽。
