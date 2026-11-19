## Review

**Date:** 2026-11-19T02:59:21Z
**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 2
**Verdict Dictated:** no

**Scope:** construction/u2-video-presentation/functional-design/ v2 三件(functional-spec.md / frontend-components.md / traceability.json),对抗式第 2 轮;评审对象绑定 git HEAD d61cc06。代码事实抽查:Curator/Views/Wiki/WikiGridCard.swift(30-92 卡片结构、150-213 LinkPreviewImage)、Curator/Views/Wiki/WikiDetailView.swift(306-330 metaLine)、Curator/Wiki/WikiItem.swift(55-99);为核实 token 事实加读 Curator/Theme/Design.swift 相关行(217/250/269/388-390,上轮记录同源)。上游:requirements.md FR5/NFR5、stories.md US5、refined-mockups 三件、contract-summary.md C1 均亲读。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | construction/u2-video-presentation/functional-design/frontend-components.md:20(对照 Curator/Views/Wiki/WikiGridCard.swift:150-202) | 挂点描述失实:「既有 LinkPreviewImage 成功回调处」不存在——LinkPreviewImage 无任何成功回调或状态上抛(KFImage 仅 .placeholder{logo} 与 .onFailureView{logo},resolved 为私有 @State,第 184-200 行 .task 也只改内部状态)。把 imageLoaded 披露给 WikiGridCard 层的角标,需新增回调/Binding 并新增 LinkPreviewImage 接口参数,属结构性改动,与「其余结构零改动」表述冲突;规格也未钉状态归属与数据流 | 改写为「新增成功态披露机制(KFImage .onSuccess → onLoaded 闭包或 Binding),imageLoaded 状态由 WikiGridCard @State 持有,DurationBadge 叠挂于封面区 overlay」,删去「既有成功回调处」表述 | Resolved (reviewer) |
| R-02 | Major | construction/u2-video-presentation/functional-design/functional-spec.md:14,30 + frontend-components.md:14-15(对照 Curator/Wiki/WikiItem.swift:90-99、CuratorTests/BilibiliVideoLinkTests.swift:122) | 显隐判据与文本来源分叉:W1/PR5.1/shouldShow 以 duration != nil 判显,但 durationLabel 对 duration ≤ 0 返回 nil(u1 已钉「非正时长不格式化」测试);C1 契约仅约束 Int?、FR2.4 允许调用方显式传入同名字段,duration=0 可达,届时角标空壳显示无文本。W2 已正确用 durationLabel 非空,同文件内两判据并存。另:DurationBadge 输入仅 duration: Int? 却声称「内部经 WikiItem.durationLabel 取文本」——实例计算属性无法从裸 Int? 获得 | shouldShow 与 W1/PR5.1 统一以 durationLabel 非 nil(等价 duration > 0)为判据;DurationBadge 输入改传 durationLabel: String?(或 item),显隐与文本同源 | Resolved (reviewer) |
| R-03 | Major | construction/u2-video-presentation/functional-design/frontend-components.md:25(对照 Curator/Views/Wiki/WikiDetailView.swift:306-330、Curator/Theme/Design.swift:250,269) | 「渲染沿既有『 · 』连接与 monospacedDigit 口径」落空:既有详情 metaLine 字体为 detailMeta(12pt,无 monospacedDigit),monospacedDigit 内建于 cardMeta(网格脚行 11pt)而非详情 meta 行——「既有口径」在该挂点不存在;且 metaSegments(item:) -> [String] 不携带段级样式信息,无法表达 M3/interaction-spec 钉死的「author 常规、时长 monospacedDigit」差异,照单实现必违反设计真相 M3 | metaSegments 返回带样式标记的段(如 (text: String, monospacedDigit: Bool)),或规格明确时长段以 detailMeta.monospacedDigit() 渲染并说明与既有 meta 行字体的关系 | Resolved (reviewer) |
| R-04 | Minor | construction/u2-video-presentation/functional-design/frontend-components.md:16,30 | 角标白字无 token:durationBadgeScrim(黑 60%)已列,但白字字色未列任何 token(Design.Palette 无纯白 token,design-system-mapping 提案表同样缺位);按 AC5.1.3/PR5.3 零魔法数,实现只能裸写 Color.white,验收口径自我违反 | Design token 新增清单补 Palette.durationBadgeText(白)一项 | Resolved (reviewer) |
| R-05 | Minor | construction/u2-video-presentation/functional-design/functional-spec.md:30 | PR5.1 三条件(封面成功 ∧ duration 非 nil ∧ 处于视频条目)与 frontend-components.md:15 纯函数签名 shouldShow(duration:imageLoaded:) 两参数不齐:「处于视频条目」无独立判据(实由 duration 非 nil 蕴含——非视频条目 duration 恒 nil),钉桩面无法逐条件对应 | PR5.1 注明第三条件蕴含于 duration 非 nil(或径直删去),与纯函数签名对齐 | Resolved (reviewer) |
| R-06 | Major | construction/u2-video-presentation/functional-design/frontend-components.md:26 + functional-spec.md:26(对照 Curator/Theme/Design.swift:250) | metaMono 钉 11pt,而同 meta 行 author 段为既有 detailMeta(12pt,Design.swift:250)——同一 HStack 两段字号 12/11 不齐。M3(mockups.md:63)只授权「author 常规字重、时长 monospacedDigit」的差异,未授权字号差;11pt 无上游溯源(design-system-mapping Typography 行的 11pt cardMeta 是网格卡角标场景,非详情 meta 行)。照单实现,详情 meta 行「… · UP 主名(12pt) · 40:12(11pt)」在 firstTextBaseline 对齐下字号跳变肉眼可见,系修 R-03 时引入 | metaMono 改钉 12pt monospacedDigit(与 detailMeta 同字号、仅加 monospacedDigit),或时长段径用 detailMeta.monospacedDigit();frontend-components.md:26 与 functional-spec.md:26 两处 11pt 表述同步改 | New |
| R-07 | Minor | construction/u2-video-presentation/functional-design/frontend-components.md:20(对照 Curator/Views/Wiki/WikiGridCard.swift:184-200) | imageLoaded 只有置真路径、无重置语义:同一卡片 PreviewSource 变更(agent 补写/清除 cover,u1 常态流程)时 LinkPreviewImage.task(id: source) 重跑、resolved=nil 走占位,而 imageLoaded 仍 true——角标在新图加载窗口内悬挂于占位图上,违反 PR5.1「当且仅当」与 AC5.1.2「占位态不显示」;按规格单行描述「回调置真,失败/占位不触发」实现即得此行为(瞬时窗口、终态自愈,故 Minor) | 规格补状态重置口径一句:PreviewSource 变更换新加载周期时 imageLoaded 置 false(如在 .task(id:) 起点重置,或 onLoaded/onFailure 成对维护) | New |

> R-01 Reviewer note: v2 如实改挂点:frontend-components.md:3,17-21 声明「封面成功状态为本单元**新增**,非既有」,钉了 onLoaded 可选回调(默认 nil,既有调用点零破坏)+ WikiGridCard `@State imageLoaded` 归属与数据流;亲核 WikiGridCard.swift:150-213,LinkPreviewImage 确无成功回调(KFImage 仅 .placeholder/.onFailureView,resolved 私有 @State),「现状」描述与代码一致

> R-02 Reviewer note: W1/PR5.1/钉桩签名/DurationBadge 输入四处置统一为 durationLabel 非 nil(functional-spec.md:14,35,46;frontend-components.md:14),显隐与文本同源;亲核 WikiItem.swift:90-91(duration ≤ 0 → nil),「等价 duration > 0」成立,0 秒空壳消除

> R-03 Reviewer note: 改为 MetaSegment 枚举段模型(.author(String)/.duration(String) 带样式归属)+ 新增 Typography.metaMono,明文「不复称既有口径」(functional-spec.md:23-27;frontend-components.md:25-26),段级样式差异可表达——但 metaMono 值钉 11pt 引入新缺陷,见 New findings 第 1 条

> R-04 Reviewer note: Palette.durationBadgeForeground(白)已列入样式行与 token 清单(frontend-components.md:15,31;PR5.3);上轮建议名 durationBadgeText 系示例,实命名 durationBadgeForeground 实质达成(白字 token 化、零魔法数可验收),且合 SwiftUI foregroundStyle 语义

> R-05 Reviewer note: PR5.1 收敛为两条件(封面成功 ∧ durationLabel 非 nil)与 shouldShow(durationLabel:imageLoaded:) 两参数签名一一对应(functional-spec.md:35,46;frontend-components.md:14),「处于视频条目」已删

### 通过面(对照评审点,无 finding)

- 覆盖:traceability.json 六条 coverage(US5.1/US5.2/FR5.1-5.3/NFR5)的 target 均指向 v2 规格内真实存在的实体(W1/W2/DurationBadge/MetaSegment/metaSegments/PR5.1-5.4/token 前缀),无空挂。
- 一致性正面核实:durationBadge* 前缀(Scrim/Foreground/Radius/PaddingH·V/Inset)与 contract-summary Notes「u2∥u3 token 前缀隔离」口径一致,且与既有 badgeText/badgeHeight/badgeHorizontalPadding(Design.swift:217,388-390,亲核)不撞名;角标文字复用 cardMeta(11pt 自带 monospacedDigit,Design.swift:269)与 design-system-mapping「复用 cardMeta」一致;meta 段序 author→duration、「 · 」连接、列表/浮层同一详情页(AC5.2.2)与 M3 及 WikiDetailView.swift:306-330 既有结构一致(分段处整段 .font(detailMeta) 可被段级覆盖,挂点真实可扩展)。
- 与上游 interaction-spec 的 DurationBadge Props(duration: Int?)偏离:系上轮 R-02/R-05 裁定的修法方向(以 durationLabel 判、显隐文本同源),refined-mockups 自署「命名与数值为提案」,偏离合法且有 v2 文内溯源,不立 finding。
- a11y:角标 accessibilityHidden 与 WikiGridCard 既有 .accessibilityElement(children: .combine)(86 行)兼容(hidden 子元素被 combine 忽略);NFR5「时长已以文字呈现于详情 meta 行」由 W2 兜底。
- 可测性:shouldShow(durationLabel:imageLoaded:)/metaSegments(item:) 纯函数钉桩、契约用例同批交付不执行,合 NFR6 与 AGENTS.md 测试纪律;durationLabel 格式不重复覆盖(u1 已测)声明属实。
- 设计层纪律:三件均为伪码/表格/token 名,无实现码。
