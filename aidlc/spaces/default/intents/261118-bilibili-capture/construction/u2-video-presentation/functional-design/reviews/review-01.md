## Review

**Date:** 2026-11-19T02:48:12Z
**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 1
**Verdict Dictated:** no
**Scope:** construction/u2-video-presentation/functional-design/ 三件(u2 产物为未跟踪新文件),评审对象绑定 git HEAD d61cc06;代码事实抽查 WikiGridCard.swift / WikiDetailView.swift / WikiItem.swift / Design.swift 均在该基线亲读。

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | Major | construction/u2-video-presentation/functional-design/frontend-components.md:20(对照 Curator/Views/Wiki/WikiGridCard.swift:150-202) | 挂点描述失实:「既有 LinkPreviewImage 成功回调处」不存在——LinkPreviewImage 无任何成功回调或状态上抛(KFImage 仅 .placeholder{logo} 与 .onFailureView{logo},resolved 为私有 @State,第 184-200 行 .task 也只改内部状态)。把 imageLoaded 披露给 WikiGridCard 层的角标,需新增回调/Binding 并新增 LinkPreviewImage 接口参数,属结构性改动,与「其余结构零改动」表述冲突;规格也未钉状态归属与数据流 | 改写为「新增成功态披露机制(KFImage .onSuccess → onLoaded 闭包或 Binding),imageLoaded 状态由 WikiGridCard @State 持有,DurationBadge 叠挂于封面区 overlay」,删去「既有成功回调处」表述 | New |
| R-02 | Major | construction/u2-video-presentation/functional-design/functional-spec.md:14,30 + frontend-components.md:14-15(对照 Curator/Wiki/WikiItem.swift:90-99、CuratorTests/BilibiliVideoLinkTests.swift:122) | 显隐判据与文本来源分叉:W1/PR5.1/shouldShow 以 duration != nil 判显,但 durationLabel 对 duration ≤ 0 返回 nil(u1 已钉「非正时长不格式化」测试);C1 契约仅约束 Int?、FR2.4 允许调用方显式传入同名字段,duration=0 可达,届时角标空壳显示无文本。W2 已正确用 durationLabel 非空,同文件内两判据并存。另:DurationBadge 输入仅 duration: Int? 却声称「内部经 WikiItem.durationLabel 取文本」——实例计算属性无法从裸 Int? 获得 | shouldShow 与 W1/PR5.1 统一以 durationLabel 非 nil(等价 duration > 0)为判据;DurationBadge 输入改传 durationLabel: String?(或 item),显隐与文本同源 | New |
| R-03 | Major | construction/u2-video-presentation/functional-design/frontend-components.md:25(对照 Curator/Views/Wiki/WikiDetailView.swift:306-330、Curator/Theme/Design.swift:250,269) | 「渲染沿既有『 · 』连接与 monospacedDigit 口径」落空:既有详情 metaLine 字体为 detailMeta(12pt,无 monospacedDigit),monospacedDigit 内建于 cardMeta(网格脚行 11pt)而非详情 meta 行——「既有口径」在该挂点不存在;且 metaSegments(item:) -> [String] 不携带段级样式信息,无法表达 M3/interaction-spec 钉死的「author 常规、时长 monospacedDigit」差异,照单实现必违反设计真相 M3 | metaSegments 返回带样式标记的段(如 (text: String, monospacedDigit: Bool)),或规格明确时长段以 detailMeta.monospacedDigit() 渲染并说明与既有 meta 行字体的关系 | New |
| R-04 | Minor | construction/u2-video-presentation/functional-design/frontend-components.md:16,30 | 角标白字无 token:durationBadgeScrim(黑 60%)已列,但白字字色未列任何 token(Design.Palette 无纯白 token,design-system-mapping 提案表同样缺位);按 AC5.1.3/PR5.3 零魔法数,实现只能裸写 Color.white,验收口径自我违反 | Design token 新增清单补 Palette.durationBadgeText(白)一项 | New |
| R-05 | Minor | construction/u2-video-presentation/functional-design/functional-spec.md:30 | PR5.1 三条件(封面成功 ∧ duration 非 nil ∧ 处于视频条目)与 frontend-components.md:15 纯函数签名 shouldShow(duration:imageLoaded:) 两参数不齐:「处于视频条目」无独立判据(实由 duration 非 nil 蕴含——非视频条目 duration 恒 nil),钉桩面无法逐条件对应 | PR5.1 注明第三条件蕴含于 duration 非 nil(或径直删去),与纯函数签名对齐 | New |

### 通过面(对照评审点,无 finding)

- 覆盖:US5.1(AC5.1.1-5.1.3)/US5.2(AC5.2.1-5.2.2)、FR5.1-5.3、NFR5 在 W1/W2/PR5.1-5.4/DurationBadge/meta 行全部有落点,traceability.json 六条 coverage 的 target 均指向规格内真实存在的实体,无空挂。
- 一致性正面核实:M1 角标位置(inset 8)/黑 60% scrim/cardMeta 11pt(cardMeta 自带 monospacedDigit,Design.swift:269)/胶囊 4/H6 V2 与 design-system-mapping 提案值一致;durationBadge* 前缀符合 refined-mockups 评审 R-03 裁定(review-01.md:23,防与既有 badgeText/badgeHeight/badgeHorizontalPadding 混淆——既有 token 亲核属实)且与 contract-summary Notes 的 u2∥u3 token 隔离口径一致;W2 段序 author→duration、分隔符「 · 」、列表/浮层同一详情页(AC5.2.2)与 M3 及 WikiDetailView 既有 metaLine 结构(306-330 行,挂点真实可扩展)一致。
- C1 依赖已实装:WikiItem.author/duration(63-65 行)/durationLabel(90-99 行,mm:ss 分钟补零、h:mm:ss 小时不补零)在 d61cc06 亲读确认;「durationLabel 格式已由 u1 的 BilibiliVideoLinkTests 覆盖」声称属实(104-122 行)。
- 可测性:纯函数提取方向合理(shouldShow/metaSegments 值驱动,契约测试同批交付不执行,符合 NFR6/AGENTS.md 测试纪律);缺陷仅在上列签名与判据问题。
- 设计层纪律:三件产物均为伪码/表格/token 名,无实现码。
- 备注(非 finding):PR5.2/PR5.3 与 accessibilityHidden、interaction-spec a11y 表一致;播放键相关 a11y 属 u3,u2 不涉及。
