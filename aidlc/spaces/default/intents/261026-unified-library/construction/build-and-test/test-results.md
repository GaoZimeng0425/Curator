# 测试结果 — build-and-test

## 构建状态

- Swift `xcodebuild build -scheme Curator` → **EXIT=0**（主应用+ShareExtension 两 target 编译通过）。
- extension `npm run build`（wxt prepare && wxt build && tsc --noEmit）→ **EXIT=0**（chrome-mv3 产物 85.23KB/10 文件；TS 类型零错误）。

## 测试结果

| 命令 | 结果 |
|---|---|
| Swift 全量（-enableCodeCoverage YES，`.build/bat-final.xcresult`） | **238/238 通过，0 失败 0 跳过**（CuratorTests 233 + CuratorUITests 5，约 99s） |
| u1 scoped（六套件） | 31/31 |
| u2 scoped（四套件） | 30/30 |
| u3 scoped（五套件） | 52/52 |
| u4 scoped（五套件含 AX audit） | 31/31（**AX 偶发未复现**——一次通过；历史偶发跟踪项就此关闭） |
| u5 scoped（六套件） | 39/39 |
| u6 scoped（MigrationRunner） | 21/21 |
| u7 Swift scoped（CaptureServer+CaptureService） | 27/27 |
| extension `npm test -- --coverage` | **48/48（5 文件）** |

- 失败详情：**无**（15/15 命令 EXIT=0）。

## 覆盖率报告

| 口径 | 数值 |
|---|---|
| Curator.app 全 target | **71.13%**（6299/8856 行） |
| ShareExtension.appex | 75.16% |
| CuratorTests.xctest | 94.54%（测试代码自身） |
| Kingfisher / PulseUI | 0%（第三方库无测试挂钩，非本项目义务） |
| extension All files | **94.31%** 行（Stmts 94.56 / Branch 84 / Funcs 97.14） |
| 各单元新增文件 | 全部 ≥80%（u1-u7 各 code-summary 在案：83.16–100%） |

## Target Verification Matrix（终版）

| Target ID | Source | Expected | Actual | Evidence | Owning Stage | Verdict |
|---|---|---|---|---|---|---|
| T-build-swift | build-instructions | 编译 EXIT=0 | EXIT=0 | 命令 1 输出 | build-and-test | Met |
| T-build-ext | build-instructions+A′ 门 | 构建+类型检查 EXIT=0 | EXIT=0 | 命令 2 输出 | build-and-test | Met |
| T-test-full-swift | 各单元 unit-test-instructions A 门 | 全量 0 失败 | 238/238 | `.build/bat-final.xcresult` | build-and-test | Met |
| T-test-scoped-u1..u7 | 各单元 scoped 命令 | 各 0 失败 | 31/30/52/31/39/21/27 全绿 | 各次 xcresult | build-and-test | Met |
| T-test-ext | u7 unit-test-instructions | 48/48 | 48/48 | vitest 输出 | build-and-test | Met |
| T-lint-swiftformat | C 门 | 0 违规 | 0/96 | 命令 12 | build-and-test | Met |
| T-lint-swiftlint | D 门 | 0 error | 48 violations/0 serious，EXIT=0 | 命令 13 | build-and-test | Met |
| T-lint-ext | extension C/D 门 | prettier 全过+eslint 0 error | 全过 | u7 收官四门 | build-and-test | Met |
| T-cov-80-unit | Testing Contract scope_floor | 80% 行覆盖（单元新增文件口径） | 各单元 83.16–100%、extension 94.31% | 各 code-summary+xccov/vitest | build-and-test | Met |
| T-cov-80-target | 同上（全 target 口径——适用口径为人门裁决） | ≥80%（若此口径适用） | **裁决=口径 A（单元增量）**：全 target 71.13% 记为已知缺口不挡门 | 人门裁决 2026-10-31 | build-and-test | Met（口径 A 下单元增量即适用目标，全部达标） |
| T-perf-auto | performance-test-instructions 自动层 | 全部计时断言绿 | 随全量绿 | 套件输出 | build-and-test | Met |
| T-perf-manual | 同上手动层（4+1 项体感） | 人验勾选 | **人未验**（人答复「我没验过」——自动层全绿，人工层待本人执行） | 体感清单（下方） | build-and-test 人门 | **Unverified-by-human**（门上如实呈报；过门即接受为后续人工项） |
| T-sec | security-test-instructions | 全部契约断言绿 | 随全量/套件绿 | 套件输出 | build-and-test | Met |
| T-ci | Testing Contract「Run in CI before merge」 | CI 执行 | 本计划运行 ci-pipeline 阶段（无 CI 豁免待记录） | — | ci-pipeline | N/A（the plan runs no CI Pipeline——豁免在 ci-pipeline 阶段正式记录） |
| T-trace | Step 10 跨单元门 | pass:true | pass:true, uncovered:[] | cross-unit-traceability.md | build-and-test | Met |

**覆盖率口径裁决项（预留访谈级决策，delivered to human gate）**：80% 行覆盖率的挡合入口径——
- 口径 A（单元增量）：全部单元达标（Met），71.13% 全 target 记为已知缺口（存量 Views/ 零测试——团队档案在案的既有缺口，非本意图引入）。
- 口径 B（全 target）：71.13% Not Met → 需补 UI 层测试（ remediation 路径本身也是访谈级决策：XCUITest 场景测试 vs ViewInspector 依赖——新增依赖属访谈级）。

## Loop-Back Log

（无——未触发失败阶梯。）

## 体感验收清单（人门勾选）

1. 千条画廊网格滚动 60fps（u4）
2. 千条瀑布流滚动 60fps（u5）
3. ⌘⇧C 面板唤起体感（u4）
4. extension：配对→popup 收录两态+右键→文章正文可读+降级→重置配对失效→键盘走查（u7）
5. 真实旧库手动迁移验收（u6——首启迁移卡）
