## Review

**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Date:** 2026-10-30T08:44:05Z
**Iteration:** 1
**Verdict Dictated:** no

### Summary

u5-design-gallery nfr-requirements 第 1 轮对抗性评审。铸号、零新攻击面声明、u4 先例锚点、依赖声明、traceability 枚举均经实测核验通过；但 review artifact（security-requirements.md）核心需求行 NFR4.7 的重试范围措辞与上游 functional-spec W2 第 5 步在 Esc 中止路径上语义分叉，需求行是下游实现与测试的直接契约，须一行修正后过闸。

### Evidence

已核验通过（均亲跑 grep/读文件，非采信自述）：

- 铸号登记：全仓 grep `NFR[0-9]+\.[0-9]+`，NFR3.5/NFR4.7/NFR6.3 仅出现于 u5 本单元产物，无撞车；既有归属 NFR3.1@u1、NFR3.2/3.3@u4、NFR3.4@u3、NFR4.1-4.4@u6、NFR4.5/4.6@u3、NFR6.1@u6、NFR6.2@u3，三个新号均为各自父号下的下一空号，继承脉络正确（security-requirements.md 头部登记表与 grep 结果一致）。
- 零新攻击面：`Curator/Views/Gallery/GallerySeams.swift:26-30` ImageReading 仅 resolve/thumbnailFileURL/libraryLocation 三只读方法（无 store）；C1 消费仅既有 find/upsert/snapshot（contract-summary 一致，Q1=A 零新动词）；无网络（KFImage 仅本地 fileURL）、无凭据。声明成立。
- u4 先例均有代码锚点：XCUITest accessibility audit = `CuratorUITests/GalleryAccessibilityAuditTests.swift`（T5）；Debug 千条样本 = `Curator/App/CuratorApp.swift:105` + `Curator/Views/ThinGalleryView.swift:31`（NFR3.5 手动层）；u4 挂点 = `Curator/Views/Gallery/GalleryGrid.swift:111` 与 `GalleryContentKit.swift:88` 的 DesignSection 预留注释；KFImage(fileURL) 既有通道 = `GallerySceneView.swift:205`、`GalleryGrid.swift:142`。
- T6 零新增依赖：Kingfisher 与 Pulse 均为既有依赖（project.yml:25-43 已含 Pulse；codekb technology-stack.md 仅列 Kingfisher 属文档滞后，产物以仓库实况为准，处理正确）。
- NFR1/NFR2/NFR7 N/A 与 fd 范围相符（u5 只做瀑布流+多选+大图，搜索/收录/网络面均属兄弟单元既有面）；NFR3.5 双层口径不虚构自动帧率（明写「无头 XCTest 测不了真实帧率」）；NFR6.3 键盘/VoiceOver/双通道条目与 frontend-components 可访问性节逐条一致。
- traceability.json：NFR1-7 全枚举；OK target NFR3.5/NFR4.7/NFR6.3 均在产物中有定义行；N/A 行均有理由。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P2 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/nfr-requirements/security-requirements.md:13 | NFR4.7 写「重试仅失败项」，上游 functional-spec.md W2 第 5 步（:22）写「可重试（仅未完成项）……选区保持供检查/重试」——Esc 中止路径下未被发起的项既非完成也非失败，两文档对重试范围口径分叉；且 NFR4.7 未提中止后选区保持，按其字面实现会使中止后未发起项不可重试，违背 fd | 将该子句改为「重试仅未完成项（失败项+中止后未发起项）；中止后选区保持供检查/重试」，与 fd W2 第 5 步对齐 | New |
| R-02 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/nfr-requirements/security-requirements.md:14 | NFR6.3 追溯列引用「BR3.8 同族」，但 BR3.8 不存在于任何 inception 工件（stories.md 仅 US/AC 编号，requirements.md 无 BR 节，全 inception 树 grep `BR[0-9]` 零命中），属悬空的家族引用 | 替换为可 grep 的锚点（如 u3 既有 NFR6.2 同族承载「类型色双值深浅」脉络）或删除该引用 | New |
| R-03 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/nfr-requirements/performance-requirements.md:9 | NFR3.5 自动层「布局快照断言」措辞与本阶段 tech-stack-decisions.md 工具链「视图层不做快照测试（项目惯例）」撞词，易被实现者误读为 SwiftUI 视图快照测试（实际指 MasonryLayout 纯函数输出的稳定性断言） | 改写为「比例修正前后分列/高度输出的纯函数断言」，消除与快照测试惯例的歧义 | New |
| R-04 | P3 | aidlc/spaces/default/intents/261026-unified-library/construction/u5-design-gallery/nfr-requirements/traceability.json:10 | 折叠口径不一：NFR5 记 OK 但 target 为折入 NFR4.7 的解释（无 NFR5.x），NFR7 记 N/A 而 security-requirements.md 威胁考量节却以 NFR7/NFR7.8 为 u5 生效约束（解码口径/本地性）——同为「无新子号、沿既有面」却用了两种状态语义 | 统一处理：如 NFR7 改 OK target 指向沿用的 NFR7.8，或两行均以同一「沿既有子号」措辞说明，使 coverage 状态可机判 | New |
