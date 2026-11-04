## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30T11:58:50Z
**Iteration:** 2
**Verdict Dictated:** no

### 复验证据（亲跑）

- 六链测试命令（unit-test-instructions.md:6 原样 + `-quiet` 复跑抓取计数）：`** TEST SUCCEEDED **`，EXIT=0，`Executed 39 tests, with 0 failures`——MasonryLayoutTests 7 / BatchTaggingTests 5 / OverlaySequenceTests 4 / BatchTagRunnerTests 6 / DesignGalleryModelTests 12 / DesignGalleryPortTests 5。
- `swiftlint`：`Found 40 violations, 0 serious in 92 files`；输出 grep `DesignGallery` = 0、grep 六个 u5 测试套件文件名 = 0（u5 生产+测试文件零违规，40 全在存量文件）。
- `grep -c "^- \[x\]" code-generation-plan.md` = 15；`grep -c "^- \[ \]"` = 0。
- `swiftformat --lint .`：`0/93 files require formatting`，EXIT=0。
- 亲读：DesignSelectionBar.swift、DesignImageCard.swift、BatchTagRunner.swift、DesignGalleryModel.swift（批次编排段）、BatchTagRunnerTests.swift、functional-spec.md W1/W2。
- 评审对象绑定 `git rev-parse --short HEAD` = 4cd7d73。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/code-generation/unit-test-instructions.md:6 | 单元测试命令缺 `-only-testing:CuratorTests/BatchTagRunnerTests` 与 `-only-testing:CuratorTests/DesignGalleryPortTests`：实测该命令只执行 28 用例，本单元另两套件共 11 用例（含 C1 真实容器全链钉字与三态状态机/停止位/重试集合用例）不在命令内；文件自身括注「若实现时拆为独立套件，scoped 命令按实际套件名补 -only-testing 链」的触发条件已成立（plan Step 9/12 明列这两个文件名）但未补链，套件表「BatchTaggingTests（含 Runner 用例）」行与实况不符。Build-and-Test 按记录命令执行将静默跳过 11/39 单元用例 | 命令补两条 -only-testing 链；套件表行按实际套件名更正 | Unresolved |
| R-02 | P2 | Curator/Views/Gallery/DesignGallery/DesignSelectionBar.swift:86 | 「重试」按钮的呈现门是 `!run.progress.failed.isEmpty`：Esc 纯中止子态（failed 空、pending 非空、retryKeys 非空）下 failureInline 整体隐藏，`model.retryBatchTagging()`（全仓唯一调用点在 :93，位于该条件块内）不可达——违背 NFR4.7「重试=失败项∪Esc 中止后未发起的项」与 fd W2 第 5 步「选区保持供检查/重试」；模型侧 retryKeys/retryBatchTagging 语义正确且有测试（BatchTagRunnerTests.testRetryKeysUnionFailedAndPendingAfterAbort），缺口仅在操作条门条件。数据面因并集幂等可用「重跑全选区」兜底，不丢数据 | 呈现门改为 `!run.retryKeys.isEmpty`（纯中止子态可加「已中止 N 项」内联文案），并补一条纯中止→重试入口可见的用例或 audit 断言 | Resolved (reviewer) |
| R-03 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/code-generation/code-generation-plan.md:85-99 | 计划勾选实况 0/15：`grep -c "^- [x]"`=0、15 行全部 `- [ ]`，与「15 步已全勾」主张不符。mtime 证据（plan 重写于 19:39:45，晚于全部 Step 5 产物）与引擎 task-marker 重置一致（勾选标记不在审批指纹内），无法区分「从未勾选」与「勾选后被重置」 | 若系引擎派发前重置则无需代码动作（人知会即可）；否则按阶段契约补勾 | Resolved (reviewer) |
| R-04 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/code-generation/code-summary.md:35 | swiftlint 计数主张「41 warning」与实测不符：本机实跑输出 `Found 40 violations, 0 serious in 92 files`（「0 error」与「u5 文件 0 违规」两点实测相符） | 更正计数或注明口径差异 | Resolved (reviewer) |
| R-05 | P3 | Curator/Views/Gallery/DesignGallery/DesignImageCard.swift:66-89 | fd W1 第 3 步「异步解码完成后淡入」未落地：缩略 KFImage 未配置 `.fade(duration:)` 或等价透明度过渡，图片本体出现是硬切（仅 imageHeight 变化有 0.2s easeOut 动画） | 补 KFImage fade 过渡，或在体感验收清单明示该取舍 | Resolved (reviewer) |

> R-01 Reviewer note: 命令半已修：六链命令亲跑 EXIT=0、39/39 绿，BatchTagRunnerTests(6) 与 DesignGalleryPortTests(5) 均在执行内，核心风险（11 用例不执行）消除。但 required action 后半未做：套件表 unit-test-instructions.md:32 行仍为「BatchTaggingTests（含 Runner 用例）」原样未更正——BatchTagRunnerTests 是独立套件却无独立表行，其覆盖项（三态状态机/重试=failed∪中止后 pending/写前读最新/留痕断言）仍挂在 BatchTaggingTests 名下，而实况 BatchTaggingTests 仅 5 个解析并集用例。按 required action 两半俱全才计 Fixed，降 P3（纯文档行失真，命令已正确）。

> R-02 Reviewer note: 呈现门已改 `!run.retryKeys.isEmpty`（DesignSelectionBar.swift:88）并加「已中止 N 项」子态文案（行 96-98，取 `run.progress.pending.count`）；model.retryBatchTagging guard 同口径（DesignGalleryModel.swift:182-185）。语义闭环核验：`testStopDuringRunLeavesRemainingPendingWithoutFurtherWrites` 钉桩纯中止态（failed 空 + pending 非空），`testRetryKeysUnionFailedAndPendingAfterAbort` 直接断言 retryKeys = failed∪pending；视图门为对该已测属性的一行绑定，项目惯例（code-generation-plan.md:126：视图层不做快照测试）明示。裁量：接受既有测试组合钉桩 + 一行绑定，「补用例或 audit 断言」备选不再强制。

> R-03 Reviewer note: `grep -c "^- [x]"` 实测 15、未勾 0，与「15 步已全勾」主张一致。

> R-04 Reviewer note: code-summary.md:35 已更正为「40 violations/0 serious」；亲跑 swiftlint 实测 40 violations/0 serious，口径吻合；u5 生产与测试文件 grep 均 0 违规，「全部存量文件」主张成立。

> R-05 Reviewer note: DesignImageCard.swift:72 `.fade(duration: 0.2)` 已落地 fd W1 第 3 步「异步解码完成后淡入」，注释明示依据。
