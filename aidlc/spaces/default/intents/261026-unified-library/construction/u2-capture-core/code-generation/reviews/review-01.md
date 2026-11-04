## Review

**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-28T11:56:19Z
**Iteration:** 1
**Verdict Dictated:** no

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Minor | Curator/Capture/MetadataFetcher.swift > func get(_:cap:) 手动重定向跟随 | 跳转环保险丝按「每跳独立 2s/4s 任务预算」实现：一旦会话形态把 3xx 交回调用方（注入的自定义 session，或未来加了透传重定向的 delegate），一条逻辑 GET 最坏 6 次物理请求可累计约 24s、fetch 步骤约 48s——超出 nfr-design R-01「单 GET 含重定向链硬上界 4s」的口径；该口径只在生产默认单 task 自动跟随时成立（代码注释与 code-summary 已承认每跳独立预算，但未给链级总期限） | 为手动跟随链加一个跨跳总期限（如整体沿用 4s 预算的截止检查），或在口径注释里显式写明回退路径的最坏上界与触发条件 | New |
| R-02 | Minor | Curator/Capture/CapturePayload.swift > enum CaptureError.internalFailure | `CaptureError.internalFailure` 全库无任何生产者：C1 容器异常按原类型（LibraryCoreError）上抛并被 CaptureServiceTests 钉死，而契约 C2 文本写「编排内部错误抛 CaptureError」——按 CaptureError 捕获的消费方（u3/u4）接不到容器失败 | 要么在编排层把 C1 非校验类异常包装为 `.internalFailure` 再上抛，要么删除该死分支并在 C2 说明里写明端口异常原样透传，二选一对齐契约文本 | New |
| R-03 | Minor | aidlc/spaces/default/intents/261026-unified-library/construction/u2-capture-core/functional-design/rules.md > BR2.4（及 functional-spec.md W2） | 规则文本仍写「补抓成功经 C1 upsert」，实现已（正确地）改走 `update()`：已核实 Curator/Stores/ItemStore.swift 的 `upsert` 命中路径只并入 tags、绝不写 title/sourceSite，按原文本用 upsert 补抓永远补不全元数据。偏差已在 code-summary 披露且论证成立，但设计记录与实现机制已分叉，后续读者或 build-and-test 可能按旧文本误判 | 在 BR2.4/W2 文本中把「C1 upsert」更正为「C1 显式 update（BR1.4）」，记录本次裁决理由 | New |
| R-04 | Minor | Curator/Capture/CaptureService.swift > baseDraft(for:type:) imageData 分支 | 空标题图片回落「图片」后，canonicalKey 按 U1 BR1.2 合成为 `manual/designImage/图片`：第二张无标题图片会在 C3 挂点之前被判重为 existing，字节被静默丢弃。code-summary 已如实披露为 u3 落地边界，但当前编排层无任何防御或提示 | 在 u3 接通道前补一道防线：要么要求 imageData 提交带非空 value（空则按可辨识错误上抛），要么改按 imageFileRef 参与判重，避免同名空标题图片静默合并 | New |
| R-05 | Minor | Curator/Capture/CaptureService.swift > storeFaviconIndependently(_:) | favicon 落盘扩展名固定 `png`：head 里声明的图标若为 .ico/.svg（测试样本即有 /icons/custom.png，但生产站点大量是 .ico），引用与实际字节类型不符，u3 ImageStore 按扩展名复制入库后画廊侧解码可能受影响 | 从声明 href 的扩展名推导 suggestedExt（白名单内），无法识别时才回落 png | New |

### Validation Tool Results

| Tool | Result | Interpretation |
|---|---|---|
| xcodebuild test -scheme Curator -only-testing:CuratorTests/CaptureTypeInferenceTests -only-testing:CuratorTests/MetadataFetcherTests -only-testing:CuratorTests/CaptureServiceTests -only-testing:CuratorTests/CapturePortTests | `** TEST SUCCEEDED **` — CapturePortTests 3/3、CaptureServiceTests 10/10、CaptureTypeInferenceTests 6/6、MetadataFetcherTests 8/8，共 Executed 27 tests, with 0 failures | 单元命令与 unit-test-instructions.md 完全一致且全绿；四套件计数与 code-summary 的 27（3/10/6/8）逐项吻合 |
| xcodebuild test -scheme Curator -enableCodeCoverage YES | `** TEST SUCCEEDED **` — Test Suite 'CuratorTests.xctest' passed，Executed 78 tests, with 0 failures (0 unexpected) | 全量 78/78 绿（既有 51 + 新增 27），零跳过（CuratorTests 内无 XCTSkip/禁用标记），既有套件未被削弱的 NEVER 规则成立；覆盖命令与计划 Step 14 记录一致 |
| xcrun xccov view --report（对上述 xcresult 抽查） | Curator.app 全 target 44.47% (2302/5177)；U2 四文件：CaptureTypeInference 100.00% (24/24)、CapturePayload 100.00% (1/1)、MetadataFetcher 94.82% (183/193)、CaptureService 88.74% (134/151)，合计 342/369 = 92.68% | 覆盖率数字逐项属实：U2 口径 92.68% ≥ 80% 硬门槛；全 target 44.47% 的缺口确系 v0.1 存量 UI 零覆盖，非本单元引入，双口径呈报与 cicd 开项留待 build-and-test 的处理符合「不放宽、呈报差距」的要求 |

### Summary

可反驳性检查全部落空：计划 15/15 打勾、traceability 19 项 OK 目标全部存在、source-manifest 11 条路径全部在盘且与摘要一致、两条验证命令均全绿（27/27 与 78/78）、覆盖率数字经 xccov 逐项复核属实；六项自报偏差（update() 替代 upsert、C2 形状迁移、10 个编排用例、note 挂 UserMark、favicon 固定 png、空标题图片判重）经对照 ItemStore/BR1.2/BR1.3 语义逐一验证均站得住。遗留五个 Minor（重定向回退路径链级预算、internalFailure 死分支、BR2.4 文本滞后、空标题图片静默判重、favicon 扩展名），均不阻断 READY。
