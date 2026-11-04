## Review

对 u5-design-gallery code-generation 已完成构建工作的第 1 轮对抗性评审。代码主体质量高：三态状态机、列归属冻结、C1/C3 端口消费与上游设计逐字对齐且测试钉桩扎实；但两处 P2（单元测试命令漏两套件、NFR4.7 纯中止子态重试入口不可达）需要修正后才能背书。

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30T11:40:28Z
**Iteration:** 1
**Verdict Dictated:** no

### 验证记录（全部亲跑，引用真实输出）

- 单元测试命令（unit-test-instructions.md 原文命令，追加 `-quiet` 两次 + 不加 ` -quiet` 一次复核）：EXIT=0，`Executed 28 tests, with 0 failures (0 unexpected)`（MasonryLayoutTests 7 / BatchTaggingTests 5 / OverlaySequenceTests 4 / DesignGalleryModelTests 12），`** TEST SUCCEEDED **`。
- 命令未覆盖的两套件单独实跑（`-only-testing:CuratorTests/BatchTagRunnerTests -only-testing:CuratorTests/DesignGalleryPortTests`）：EXIT=0，`Executed 11 tests, with 0 failures`（6+5），`** TEST SUCCEEDED **`。
- 全量主张：`xcrun xcresulttool get test-results tests --path .build/curator-u5.xcresult` → 225 Passed / 0 Failed。按套件对账：u5 新增 39 单元（7+5+4+6+12+5）+ GalleryAccessibilityAuditTests 第 5 例（4 既有+1 新）→ 225−40=185，与「185 既有零削弱」精确一致。
- 覆盖率主张：`xcrun xccov view --report .build/curator-u5.xcresult` → Curator.app target 71.87%（6173/8589）；u5 九文件 96.83/100/100/100/93.23/89.83/89.73/83.16/80.56 与 code-summary 逐字一致，合计 1022/1151=88.79%≈88.8%。
- lint 主张：`swiftlint` → `Found 40 violations, 0 serious in 92 files`（0 error 属实；u5 文件仅出现在 Linting 进度行，0 违规属实；warning 总数 40≠主张 41，见 P3）；`swiftformat --lint .` → `0/93 files require formatting, 8 files skipped`，EXIT=0，与主张逐字一致。
- 计划勾选主张：`grep -c "^- \[x\]"` = **0**（主张 15）；`grep -c "^- \[ \]"` = 15。mtime：plan 19:39:45 晚于 traceability.json 19:38:58、早于 reviewed-source TSV 19:40:28——与引擎派发前 task-marker 重置的痕迹一致，但「15 步已全勾」不是盘上实况（P3）。
- source-manifest 18/18 路径逐一存在；traceability 7 行 OK target 全部为现存文件；upstream_ids（AC2.2.1-4 见 stories.md:80-83；NFR3.5/NFR4.7/NFR6.3 见本单元 nfr-requirements）全部真实。
- TDD 红证据：`.build/u5-red-{masonry,batchtagging,runner,model,audit}.log` 存在且含真实编译错误红（如 `cannot find type 'BatchTagRunner' in scope`）。
- project.yml 工作树 diff 全部为 u1-u3 遗留内容（Pulse/ShareExtension/CODE_SIGNING），与「u5 对 project.yml 零改动」主张一致；`Curator.xcodeproj/`（pbxproj/xcscheme 重生成）已列入 manifest。

### 契约符合性核查（通过项摘要）

- BatchTagRunner 与 security-design 逐字对齐：三态集合（启动全 pending）、停止位（Esc 不取新项、在途当项跑完，`Task.yield` 保证 Esc 可投递）、`retryKeys = failed ∪ pending`、逐项写前读最新（`find(key)` 为合并基线）、失败必经记录器留痕、@MainActor 串行无并发写——均有对应测试钉桩（BatchTagRunnerTests 6 例）。
- C1：`upsert` 命中 appendTags 并集（LibraryCorePort/ItemChange 钉字）；DesignGalleryPortTests 用真实 inMemory ItemStore 回读断言并集且其他字段不动；find 落空按失败落态不建幽灵写。
- C3 只读三方法：ThumbnailState 缩略优先→resolve 回落→占位链经真实 ImageStore 钉桩；LargeImageOverlay 原图 resolve + 缩略先行；FinderReveal 经 libraryLocation；无目录布局假设。
- MasonryLayout 冻结语义与 performance-design 一致：`refined` 保留列归属与 key 序仅调高度（测试含「从零重分会换列」的反证）；跨档/条目集变化才全量重算；220-280 夹取、间距 12、caption 34、4:3 默认、千条计时断言全部落地；KFImage fileURL 本地通道 + 降采样 + cancelOnDisappear。
- Esc 三态路由（关浮层→中止批次→清选区）、⌘点选/空格选中、右键打标签入口、选中双通道（琥珀描边+勾选角标）、←→ 端点禁用、浮层快照序列不吸收新收录——均与 fd/security-design 对齐且有测试或 audit 覆盖；audit 真实发现两处可访问性问题并修复（偏差 4 如实记录）。
- 偏差 1（xcodegen×4 + 裁决 A 在案）与偏差 2（六套 Red 一次性编写）与盘上证据（重生成物、red log）一致，如实披露，接受。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P2 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/code-generation/unit-test-instructions.md:6 | 单元测试命令缺 `-only-testing:CuratorTests/BatchTagRunnerTests` 与 `-only-testing:CuratorTests/DesignGalleryPortTests`：实测该命令只执行 28 用例，本单元另两套件共 11 用例（含 C1 真实容器全链钉字与三态状态机/停止位/重试集合用例）不在命令内；文件自身括注「若实现时拆为独立套件，scoped 命令按实际套件名补 -only-testing 链」的触发条件已成立（plan Step 9/12 明列这两个文件名）但未补链，套件表「BatchTaggingTests（含 Runner 用例）」行与实况不符。Build-and-Test 按记录命令执行将静默跳过 11/39 单元用例 | 命令补两条 -only-testing 链；套件表行按实际套件名更正 | New |
| R-02 | P2 | Curator/Views/Gallery/DesignGallery/DesignSelectionBar.swift:86 | 「重试」按钮的呈现门是 `!run.progress.failed.isEmpty`：Esc 纯中止子态（failed 空、pending 非空、retryKeys 非空）下 failureInline 整体隐藏，`model.retryBatchTagging()`（全仓唯一调用点在 :93，位于该条件块内）不可达——违背 NFR4.7「重试=失败项∪Esc 中止后未发起的项」与 fd W2 第 5 步「选区保持供检查/重试」；模型侧 retryKeys/retryBatchTagging 语义正确且有测试（BatchTagRunnerTests.testRetryKeysUnionFailedAndPendingAfterAbort），缺口仅在操作条门条件。数据面因并集幂等可用「重跑全选区」兜底，不丢数据 | 呈现门改为 `!run.retryKeys.isEmpty`（纯中止子态可加「已中止 N 项」内联文案），并补一条纯中止→重试入口可见的用例或 audit 断言 | New |
| R-03 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/code-generation/code-generation-plan.md:85-99 | 计划勾选实况 0/15：`grep -c "^- [x]"`=0、15 行全部 `- [ ]`，与「15 步已全勾」主张不符。mtime 证据（plan 重写于 19:39:45，晚于全部 Step 5 产物）与引擎 task-marker 重置一致（勾选标记不在审批指纹内），无法区分「从未勾选」与「勾选后被重置」 | 若系引擎派发前重置则无需代码动作（人知会即可）；否则按阶段契约补勾 | New |
| R-04 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/code-generation/code-summary.md:35 | swiftlint 计数主张「41 warning」与实测不符：本机实跑输出 `Found 40 violations, 0 serious in 92 files`（「0 error」与「u5 文件 0 违规」两点实测相符） | 更正计数或注明口径差异 | New |
| R-05 | P3 | Curator/Views/Gallery/DesignGallery/DesignImageCard.swift:66-89 | fd W1 第 3 步「异步解码完成后淡入」未落地：缩略 KFImage 未配置 `.fade(duration:)` 或等价透明度过渡，图片本体出现是硬切（仅 imageHeight 变化有 0.2s easeOut 动画） | 补 KFImage fade 过渡，或在体感验收清单明示该取舍 | New |
