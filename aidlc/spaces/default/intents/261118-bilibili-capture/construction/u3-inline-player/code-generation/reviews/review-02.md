## Review

**Date:** 2026-11-19T06:28:09Z
**Verdict:** READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 2
**Verdict Dictated:** no
**Commit:** d61cc06(评审对象=工作区;六 writes sha256 与 reviewed-source-bb5c9c03f644.tsv 逐一相符,无评审后漂移)

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P2 (Major) | Curator/Views/Wiki/BilibiliPlayerView.swift:143-156 | 超时路径脱离主 actor:BilibiliPlayerCoordinator 非 @MainActor,startTimeout 的无隔离 Task{} 在全局并发执行器上恢复,timedOut() ①跨线程调用 webView.stopLoading()(WebKit 主线程 API)②经 onOutcome 在非主线程写 SwiftUI @State(phase = .unavailable)③closed/timeoutTask 与主线程路径(didCommit/shutDown/reportFailure)无同步并发读写。超时恰是 AC4.1.5 断网主场景,非罕见竞态而是确定性触发 | 协调器标 @MainActor(或计时 Task 改为 Task { @MainActor in … });纯函数与测试面不变,一处改动 | Resolved (reviewer) |
| R-02 | P3 | Curator/Capture/BilibiliVideoLink.swift:5-10 | 「仅注释更正、git diff 核实零代码」按指示口径不可执行:文件 untracked 从未入库,u1 基线字节无 git 路径可恢复。替代证据:u1 终态快照哈希 d1f0bf5f→现 0411adc4(确有变更);u1 契约测试 BilibiliVideoLinkTests.swift 哈希 f2c45a5e 与 u1 终态一致(语义钉桩未动);现实现表面与 C2 四函数一一对应——与「仅注释」声明相符,但系推断而非字节核实 | 单元收口时对触碰文件落 commit(或引擎留存 pre/post 快照),使下一轮「git diff 核实」可执行 | Resolved (reviewer) |
| R-03 | P3 | Curator/Theme/Design.swift:273-275 | token 注释称「黑 scrim 之上按 M2 状态C 呈白系次要字」,实现取 Palette.inkSecondary(浅色模式 0x545460 深墨)——注释与实现自相矛盾;浅色模式黑 40% scrim 上 13pt 深墨字对比度存疑(code-summary 已列眼验点,但矛盾双方不能同时成立) | 检查点裁定后统一:回签白系则改视图取色并同步注释;维持 inkSecondary 则改注释为如实口径 | Resolved (reviewer) |
| R-04 | P3 | construction/u3-inline-player/code-generation/code-summary.md:43-53 | httpRejected 通道钉而不发射(functional-spec A3:「信号集构造期以真实样本校准」),实现顺延至检查点后——但眼验点清单 1-8 无「已删视频/拒绝页(player.html 200)」实测条目,A3 校准承诺缺收口出口 | 眼验清单补一条拒绝页实测条目;或把 httpRejected 信号采集显式列为未完结项移入下轮计划 | Resolved (reviewer) |
| R-05 | P3 | construction/u3-inline-player/nfr-requirements/security-requirements.md:12 | NFR-S2 字面「WebView 内不执行站外内容」与子框架一律 .allow(BilibiliPlayerView.swift:99-103)有张力;traceability 判 NFR-S2=OK 依赖「主框架口径」解释,而该解释未回签进 NFR 文本 | 在 NFR-S2(或 code-summary)显式写明「子框架不在主框架裁决口径内、放行为播放器功能前提」,消除字面违约 | Resolved (reviewer) |
| R-06 | P3 | CuratorTests/InlinePlayerTests.swift:17-20 | 用例断言文案宣称「含 m/裸 host、带 query」,实际只钉 www 形态+query——文案与覆盖面不符(测试鉴别力小缺口,m./裸 host 是 C2 承认的直链 host) | 补 m.bilibili.com 与裸域两断言,或收窄文案为「www 形态带 query」 | Resolved (reviewer) |

> R-01 Reviewer note: BilibiliPlayerView.swift:62 类级 @MainActor 落实:closed/timeoutTask/firstLoadPending/onOutcome 全部主 actor 钉死;startTimeout(148-157)内非分离 Task 继承主 actor 隔离(SE-0316 口径,sleep 恢复仍在主 actor),timedOut 的 stopLoading(WKWebView 主线程契约)与 onOutcome 写 @State 的线程契约成立;shutDown/didCommit 的 cancel 与 timedOut 恢复同在主 actor 串行,closed 闸防重复发射,上轮列举的三处竞态全部消除。备注(记录性,不改结论):工程 SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor(project.yml:10)下上轮该类本已隐式主隔离,显式标注使正确性不再依赖构建设置——修复方向无论如何成立且更稳

> R-02 Reviewer note: 按「无动作(留痕)」口径:引擎 pre/post 快照链(385adf0b→bb5c9c03 两 TSV)已核 BilibiliVideoLink.swift 两轮哈希同为 0411adc4,本轮零改动由字节证据可证;上轮 required action 的「引擎留存快照」替代路径已满足(本轮「git diff 核实」类检查已可执行),触碰文件落 commit 仍按原文留单元收口顺延(P3 非阻塞)

> R-03 Reviewer note: Design.swift:273-275 注释「白系」表述已删,改为如实口径「字号本档、颜色由调用侧统一取 inkSecondary、有/无 cover 两形态同色、浅色可读性列检查点眼验项」;与 VideoPlaybackArea.swift:257 实际取色(inkSecondary)零矛盾,眼验点 4 保留浅色对比度观察项——矛盾双方不能同时成立的问题已消除

> R-04 Reviewer note: code-summary.md 眼验点补第 9 条「真实拒绝页实测」:样本类型(失效/删稿/仅登录可见)、观察落点(didFail/timeout/200 拒绝页三分)、NFR-S4 采集约束、回签后补发射端接线的承诺齐备——A3「信号集构造期以真实样本校准」有了明确收口出口

> R-05 Reviewer note: security-requirements.md:13 补口径显式化:「不执行站外内容」指主框架导航,子框架与静态资源加载不限域(播放器功能前提),仅主框架受 allowsMainFrameNavigation 裁决——与 BilibiliPlayerView.swift:106-110 子框放行实现一致,与 traceability NFR-S2=OK 判定的解释口径回签进 NFR 文本,字面违约消除

> R-06 Reviewer note: InlinePlayerTests.swift:21-30 补 m.bilibili.com(带尾斜杠)与裸 host(bilibili.com 无 www)两类断言,断言文案与覆盖面相符;静态核对 u1 bvid(fromDirect:)(directHosts 确含 bilibili.com/www/m 三形态,BV 体 10 位 [0-9A-Za-z] 校验通过:「1GJ411x7h7」「1xx411c7mD」均 10 位、尾斜杠被 split 丢弃)三类断言均会绿——覆盖缺口闭合且新增断言与实现一致

### 验证记录(亲跑,2026-11-19)

- 评审对象绑定:六个 writes 文件 sha256 与 reviewed-source-bb5c9c03f644.tsv 逐一相符;两轮 TSV 哈希对比界定本轮源码变更面=Design.swift/BilibiliPlayerView.swift/InlinePlayerTests.swift 恰三文件,与修复声明六项一一对应;VideoPlaybackArea.swift/WikiDetailView.swift/BilibiliVideoLink.swift 哈希与上轮相同(零改动)。
- 亲跑:`xcodegen generate` exit 0;`xcodebuild build`(platform=macOS)exit 0;`xcodebuild build-for-testing` exit 0(仅编译测试 bundle,未执行任何测试——AGENTS.md 2026-11-12 口径);`swiftformat --lint` 0/4 files require formatting;`swiftlint lint --quiet` 三新文件零输出。
- R-01 对抗推演(Task 继承与 Coordinator 生命周期):非分离 Task 于 @MainActor 方法内创建即继承主 actor;Task.sleep 抛取消被 try? 吞后 guard !Task.isCancelled 返回,cancel 与恢复续体同在主 actor 串行;closed 闸在 report 前置位,timeout→dismantle→迟到 didFail 无重复发射路径;timedOut 的 webView nil 早退仅在 dismantle 已跑(任务已取消)时不可达;updateNSView 闭包重绑与超时发射同在主 actor。WKNavigationDelegate 协议面(SDK 侧 @MainActor)与类级标注一致,Swift 6 语言模式编译零错。
- 隔离边界封闭性:全仓 grep 证实 BilibiliPlayerView 唯一调用方=VideoPlaybackArea.playingStage(:217),VideoPlaybackArea 唯一挂点=WikiDetailView(:410),BilibiliPlayerCoordinator 无文件外引用——主 actor 契约无旁路入口。
- 测试面:14 用例计数与 traceability Step6 相符(新增断言收在既有方法内,不改变用例数);CuratorTests 目标 SWIFT_DEFAULT_ACTOR_ISOLATION=nonisolated 下测试类显式 @MainActor 正确。
- 上轮五项 Minor 与一项 Major 全部核实为真修复,无未决 Critical/Major;R-02 收口 commit 为顺延项(P3)。
