<!-- INVARIANT: examples are single-line HTML comments so a fresh template parses to total=0 (MEMORY_EMPTY). Do NOT un-comment or split across lines. t100 guards this. -->
> This file is kept up to date automatically while the stage runs. Add observations at the review step, not by editing here directly.

## Interpretations
<!-- example: 2026-05-29T10:14:32Z — chose REST over GraphQL; the consuming team only needs CRUD, revisit if subscriptions land -->

## Deviations
<!-- example: 2026-05-29T10:14:32Z — skipped the optional caching layer the stage prose suggested; the dataset is small enough that it adds risk -->

## Tradeoffs
<!-- example: 2026-05-29T10:14:32Z — picked TDD over BDD this run; the team is unit-first and the domain is well-understood -->

## Open questions
<!-- example: 2026-05-29T10:14:32Z — confirm the retention window with compliance before the next stage hardens the schema -->

## Interpretations
- 2026-11-01T05:46:34Z — cd-config「③从 project.yml CODE_SIGNING_ALLOWED=NO 拨回真签名」解读为「构建期保持 NO、导出后 octok-dev 手签并带各自 entitlements」：手签不需要 profile，绕开 Xcode 27 对 App Group 的构建期阻点（u3 裁定背景），语义上仍是拨回真签名。

## Deviations
- 2026-11-01T05:46:34Z — 发布门 A 全量重跑首跑失败于 CuratorUITests/GalleryAccessibilityAuditTests.testDesignGalleryAccessibilityAudit（126 行「选区操作条未出现」）——日志实证第三方覆盖窗（NemoNotch/crisp.app/Browser）拦截 XCUITest 事件合成、中断监控耗 25s；隔离复跑同用例 PASSED（57s）。按 NEVER 规则未跳过未放宽，全流水线整体重跑取干净全绿记录。
- 2026-11-01T06:12:09Z — Tradeoff：脚本内联全量双栈门（默认必跑，--skip-gates 仅冒烟调试）——每次发布慢 ~5min 但保证「发布=门全绿」不可绕；单人本地无 CI 场景下这是唯一强制位。
- 2026-11-01T06:12:09Z — Interpretation：脚本调试三趟失败均如实入 deployment-log 失败趟表（xcresult 需先 rm；bash $VAR 后跟全角括号会被吸进变量名）——发布日志记失败趟而非只记成功趟，审计留痕。
