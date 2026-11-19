## Review

**Date:** 2026-11-19T06:10:36Z
**Verdict:** NOT-READY
**Reviewer:** aidlc-architecture-reviewer-agent
**Iteration:** 1
**Verdict Dictated:** no
**Commit:** d61cc06(评审对象=工作区;六文件 sha256 与 reviewed-source-385adf0b5419.tsv 逐一相符,无评审后漂移)

### Findings

| ID | Severity | Location | Finding | Required action | Status |
|---|---|---|---|---|---|
| R-01 | P2 (Major) | Curator/Views/Wiki/BilibiliPlayerView.swift:143-156 | 超时路径脱离主 actor:BilibiliPlayerCoordinator 非 @MainActor,startTimeout 的无隔离 Task{} 在全局并发执行器上恢复,timedOut() ①跨线程调用 webView.stopLoading()(WebKit 主线程 API)②经 onOutcome 在非主线程写 SwiftUI @State(phase = .unavailable)③closed/timeoutTask 与主线程路径(didCommit/shutDown/reportFailure)无同步并发读写。超时恰是 AC4.1.5 断网主场景,非罕见竞态而是确定性触发 | 协调器标 @MainActor(或计时 Task 改为 Task { @MainActor in … });纯函数与测试面不变,一处改动 | New |
| R-02 | P3 | Curator/Capture/BilibiliVideoLink.swift:5-10 | 「仅注释更正、git diff 核实零代码」按指示口径不可执行:文件 untracked 从未入库,u1 基线字节无 git 路径可恢复。替代证据:u1 终态快照哈希 d1f0bf5f→现 0411adc4(确有变更);u1 契约测试 BilibiliVideoLinkTests.swift 哈希 f2c45a5e 与 u1 终态一致(语义钉桩未动);现实现表面与 C2 四函数一一对应——与「仅注释」声明相符,但系推断而非字节核实 | 单元收口时对触碰文件落 commit(或引擎留存 pre/post 快照),使下一轮「git diff 核实」可执行 | New |
| R-03 | P3 | Curator/Theme/Design.swift:273-275 | token 注释称「黑 scrim 之上按 M2 状态C 呈白系次要字」,实现取 Palette.inkSecondary(浅色模式 0x545460 深墨)——注释与实现自相矛盾;浅色模式黑 40% scrim 上 13pt 深墨字对比度存疑(code-summary 已列眼验点,但矛盾双方不能同时成立) | 检查点裁定后统一:回签白系则改视图取色并同步注释;维持 inkSecondary 则改注释为如实口径 | New |
| R-04 | P3 | construction/u3-inline-player/code-generation/code-summary.md:43-53 | httpRejected 通道钉而不发射(functional-spec A3:「信号集构造期以真实样本校准」),实现顺延至检查点后——但眼验点清单 1-8 无「已删视频/拒绝页(player.html 200)」实测条目,A3 校准承诺缺收口出口 | 眼验清单补一条拒绝页实测条目;或把 httpRejected 信号采集显式列为未完结项移入下轮计划 | New |
| R-05 | P3 | construction/u3-inline-player/nfr-requirements/security-requirements.md:12 | NFR-S2 字面「WebView 内不执行站外内容」与子框架一律 .allow(BilibiliPlayerView.swift:99-103)有张力;traceability 判 NFR-S2=OK 依赖「主框架口径」解释,而该解释未回签进 NFR 文本 | 在 NFR-S2(或 code-summary)显式写明「子框架不在主框架裁决口径内、放行为播放器功能前提」,消除字面违约 | New |
| R-06 | P3 | CuratorTests/InlinePlayerTests.swift:17-20 | 用例断言文案宣称「含 m/裸 host、带 query」,实际只钉 www 形态+query——文案与覆盖面不符(测试鉴别力小缺口,m./裸 host 是 C2 承认的直链 host) | 补 m.bilibili.com 与裸域两断言,或收窄文案为「www 形态带 query」 | New |

### 裁量裁定(评审点 3,独立裁)

- (a) 站外非 link-activation 拦死不弹浏览器:**裁定合理,维持**。PR4.2/NFR-S2 的浏览器处置语义挂在「外部 link-activation」(用户手势)上;服务端重定向无手势语义,自动弹 tab 反成 drive-by 风险;与 MarkdownHTML 先例判别结构一致。
- (b) httpRejected 枚举在而不发射:**方向合理,收口缺出口**(已列 P3)。通道+四输入判定+测试钉桩齐备;采集受 NFR-S4(禁读页面内容)约束、需真实样本,顺延有据——但 A3 承诺须有兑现路径。
- (c) 子框架不限制:**裁定合理,维持**。player.html 运行依赖 hdslb.com 等非 bilibili.com 域 CDN,子框域白名单会破坏播放;风险由 nonPersistent store+零凭据+主框架锁收窄。字面张力已列 P3 要求显式化。

### 验证记录(亲跑,2026-11-19)

- 哈希核对:六 manifest 文件 sha256 == reviewed-source-385adf0b5419.tsv(评审对象无漂移);u1 五文件哈希==u1 终态快照(ac806173,00:37),u2 的 WikiGridCard/DurationBadge/VideoPresentationTests 哈希==u2 manifest——u1/u2 成果零触碰属实;Design/WikiDetailView 的 git diff 中 u3 增量(token 三组+previewSection 挂点)与 u2 增量(durationBadge 族/MetaSegment)按 hunk 干净分离。
- Esc 链路实证:WikiSceneView.swift:246-247(grid 布局 Esc→detailPanelShown=false→出树→dismantle),注释声明非虚构。
- `xcodegen generate` 退出码 0;`xcodebuild build`(platform=macOS)退出码 0;`xcodebuild build-for-testing` 退出码 0(仅编译测试 bundle,未执行任何测试——AGENTS.md 2026-11-12 口径)。
- `swiftformat --lint` 六文件 0/6 require formatting;`swiftlint lint --quiet` 三新文件零输出。
- 14 用例与计划 Step6 逐条对应(7 videoSupport+5 导航轴+1 四输入+1 token 数值钉);测试不执行,符合契约 custom。
- 设计 v3 落实逐项核对:C2 回签三态/四输入/五轴(含首载后同域判定合并的收敛,已在纯函数注释与测试双钉)/配置四项/失败同步 stopLoading/dismantle/10s 取消型计时/M2 无 cover 胶囊文案/「在 B 站打开」只开浏览器不变态/卸载归零——除上表所列外均落实。
