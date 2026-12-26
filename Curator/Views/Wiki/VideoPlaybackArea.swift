import SwiftUI

// MARK: - 播放区纯逻辑（US4.1/US4.2；契约 C2 回签版，2026-11-19）

//
// 三纯函数 + 导航结果枚举：五态状态机（W1）的全部判定收在这里，零 UI 依赖零 IO——
// 契约测试值驱动直钉（PR4 全钉桩面），视图只认输入不猜。

/// 播放支持三态（PR4.7 / 契约 C2 回签版）：仅 BV 直链可播；av/b23 退化；其它不呈现播放区。
nonisolated enum VideoSupport: Equatable {
    /// BV 形态直链（u1 解析原样保留大小写），可构造 playerURL 站内播放
    case playable(bvid: String)
    /// 退化「在 B 站打开」（av 形态无编排期换 bvid、b23 需重定向解析——播放路径纯静态不出网，NFR-S3）
    case degraded
    /// 不呈现播放区（非 B 站 / 番剧 ss·ep / live / 无 url）
    case hidden
}

nonisolated enum VideoPlaybackLogic {
    /// 首载到 didCommit 的初始超时阈值（W1：10s 无 didCommit → timeout；
    /// A3 生效——阈值与拒绝页信号集在构造期以真实样本校准，检查点眼验后可回签调整）
    static let commitTimeout: TimeInterval = 10

    /// 主框架导航结果（PR4.4：unavailable 判定的唯一输入，仅自 playing）。
    /// .httpRejected 的信号集（200 但命中拒绝页）同样按 A3 构造期校准——本枚举钉通道
    /// 与函数形状，协调器当前不发射该值（真实样本到位后补信号采集，判定函数不变）。
    enum NavigationOutcome: Equatable {
        /// 主框架加载失败（didFailProvisional / didFail）
        case didFail
        /// 首载超时（10s 无 didCommit）
        case timeout
        /// 200 但命中拒绝页信号（通道已钉、未接线；A3 构造期校准）
        case httpRejected
        /// 正常到达（didCommit）——永不转入 unavailable
        case normal
    }

    /// 三态判定（W1 起步分支 / 契约 C2 回签版）：`bvid(fromDirect:)` 返回 BV 形态
    /// → 可播；返回 av 形态或 isShortLink → 退化；其它（nil/非 B 站/ss/ep/live/专栏）→ 隐藏。
    /// 偏差在案（AC4.2.1 av 播放）：av 存量无编排期换 bvid，站内播放必坏参数，
    /// 与 b23 同归退化「在 B 站打开」——影响面仅收录功能上线前的 av 直链旧条目。
    static func videoSupport(from url: String?) -> VideoSupport {
        guard let url, let parsed = URL(string: url) else { return .hidden }
        if let token = BilibiliVideoLink.bvid(fromDirect: parsed) {
            // bvid(fromDirect:) 只返回 BV… / av<数字> 两种形态（u1 token 解析），
            // 前缀分流即三态判定——不再触碰网络或存储（播放判定纯静态，NFR-S3）
            return token.hasPrefix("BV") ? .playable(bvid: token) : .degraded
        }
        if BilibiliVideoLink.isShortLink(parsed) {
            return .degraded
        }
        return .hidden
    }

    /// unavailable 判定（PR4.4 四输入）：三类失败信号 → true；正常到达 → false。
    /// 视图侧只在本函数为 true 时离开 playing 态。
    static func shouldBecomeUnavailable(outcome: NavigationOutcome) -> Bool {
        switch outcome {
        case .didFail, .timeout, .httpRejected: true
        case .normal: false
        }
    }

    /// 主框架导航裁决（PR4.2 / NFR-S1 / NFR-S2，对齐 MarkdownHTML 先例的判别结构）：
    /// 首载（本视图自己发起的 player.html load）无条件放行；首载后只认 *.bilibili.com 域——
    /// 站内 link-activation（点赞/弹幕开关等站内交互的主框架跳转）放行，
    /// 站外 link-activation 拦下交系统浏览器（调用方处置，NFR-S2）；
    /// 站内非 link-activation（重定向续载，player.html 直链实测 200 零重定向，
    /// 此分支为条件性风险预案——评审 Major-3）放行，站外非 link-activation 直接拦死。
    ///
    /// 偏差记录（对齐先例）：MarkdownHTML 对站内 link-activation 也一律交系统浏览器；
    /// 播放器放宽为「站内交互允许续用 WebView」——C2 回签（2026-11-19）确认为唯一权威。
    /// isLinkActivation 与首载后的域判定在此收敛为同口径（两轴返回值相同），保留在签名里：
    /// 调用方按它分派「交浏览器 vs 拦死」，测试矩阵按它钉五轴。
    static func allowsMainFrameNavigation(isFirstLoad: Bool, isLinkActivation: Bool, host: String?) -> Bool {
        if isFirstLoad {
            return true
        }
        return isBilibiliHost(host)
    }

    /// *.bilibili.com 域判定（裸域或任意子域；b23.tv 不在内——短链属站外跳转语义）
    private static func isBilibiliHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return host == "bilibili.com" || host.hasSuffix(".bilibili.com")
    }
}

// MARK: - 详情页播放区（五态：cover/playing/unavailable + hidden/degraded 起步；US4.1/AC4.1.1-4.1.6）

//
// W1 状态机的视图面：起步三态由 videoSupport 纯函数定（cover 态零 WebView——懒加载门控
// NFR-P1/PR4.1）；点击播放键 → playing（WKWebView 原位换入，autoplay 由 URL 参数承载）；
// 导航结果经 shouldBecomeUnavailable 判定 → unavailable（仅自 playing）。
// 「在 B 站打开」复用既有打开原链动作（LinkOpener），点击只开浏览器不变态（PR4.5）。

struct VideoPlaybackArea: View {
    /// 只认这三样，不认整个条目：库里的条目与来源目录里还没收藏的视频（B 站 / Dia 目录）共用同一个播放区
    /// （2026-11-29 用户：「B 站视频在没收藏的时候, 无法观看」）。id 只用来在换条目时把状态归零。
    let id: String
    let url: String?
    let cover: String?

    @Environment(\.linkOpener) private var linkOpener
    @State private var phase: PlaybackPhase
    /// 播放器页面到了没有；没到之前封面留着，播放键的位置转圈
    @State private var playerArrived = false
    /// 播放键 hover（M2 状态A：scale 1.06 / smooth 0.15s，只动 transform）
    @State private var playHovered = false

    /// 五态（W1）：bvid 只随 playing 携带（点击时从 videoSupport 现场解析，不缓存防条目漂移）
    private enum PlaybackPhase: Equatable {
        case hidden
        case degraded
        case cover
        case playing(bvid: String)
        case unavailable
    }

    init(item: WikiItem) {
        self.init(id: item.id, url: item.url, cover: item.cover)
    }

    init(id: String, url: String?, cover: String?) {
        self.id = id
        self.url = url
        self.cover = cover
        // 起步三态由纯函数定（W1 判定表）：视图层不猜
        _phase = State(initialValue: Self.initialPhase(url: url))
    }

    var body: some View {
        Group {
            switch phase {
            case .hidden:
                EmptyView()
            case .degraded:
                degradedRow
            case .cover:
                if cover != nil {
                    coverStage
                } else {
                    playableCapsule
                }
            case let .playing(bvid):
                playingStage(bvid: bvid)
            case .unavailable:
                if cover != nil {
                    unavailableStage
                } else {
                    unavailableCapsule
                }
            }
        }
        // 卸载语义（AC4.1.4/PR4.3）：切条目全态归零，下次进入从起步态重来。详情内容本就
        // 按条目 id 重建（整树换新），本 onChange 是同一卸载语义的第二道闸——
        // Esc 不在此自处理：网格浮层的 Esc 由场景层键盘监视器收浮层（WikiSceneView
        // SceneKeyboardShortcuts「\u{1B} → detailPanelShown = false」），浮层移除 →
        // 本视图出树 → dismantleNSView → stopLoading 停播，卸载链路既有、无需自建。
        .onChange(of: id) { _, _ in
            playHovered = false
            phase = Self.initialPhase(url: url)
        }
        .accessibilityIdentifier("wiki-playback-area")
    }

    // MARK: cover 态（M2 状态A）

    /// 16:9 封面 + 中央播放键（内边距贴详情内容边——既有正文口径，M2）
    private var coverStage: some View {
        coverCanvas
            .overlay { playButton }
            .clipShape(playAreaShape)
    }

    /// 16:9 画布：占位底 + 封面（加载中转圈，失败或没有图画站点图标）。
    /// 转圈与图标放在播放键下方：正中被播放键盖着，看不见
    private var coverCanvas: some View {
        Rectangle()
            .fill(Design.Palette.imagePlaceholder)
            .aspectRatio(Design.Metrics.playAreaAspect, contentMode: .fit)
            .overlay {
                LoadingImage(
                    source: coverURL.map(PreviewSource.image),
                    fitting: Self.coverFitting,
                    statusOffset: Design.Metrics.playAreaStatusOffset,
                    fallback: { _ in
                        SiteLogoView(host: pageHost, size: Design.Metrics.playAreaLogoSize)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(ImageStatusText.failed)
                    }
                )
            }
    }

    /// 按详情正文列宽缩图
    private static let coverFitting = CGSize(
        width: Design.Metrics.detailMaxWidth,
        height: Design.Metrics.detailMaxWidth / Design.Metrics.playAreaAspect
    )

    /// 中央播放键（M2 状态A）：44pt 圆、黑 40% scrim 圆底、白 play.fill；
    /// hover scale 1.06/0.15s；焦点环=系统 Button 既有处理（键盘可达，AC4.1.6/NFR5）
    private var playButton: some View {
        Button {
            startPlaying()
        } label: {
            Image(systemName: "play.fill")
                // 图标字取圆径 0.4 档（同 SiteLogoView 芯片字母 0.56 的内联比例先例）
                .font(.system(size: Design.Metrics.playButtonSize * 0.4, weight: .semibold))
                .foregroundStyle(Design.Palette.playButtonForeground)
                .frame(width: Design.Metrics.playButtonSize, height: Design.Metrics.playButtonSize)
                .background(Circle().fill(Design.Palette.playButtonScrim))
                .scaleEffect(playHovered ? Design.Metrics.playIconScale : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(Design.Motion.playButtonHover) { playHovered = hovering }
        }
        .accessibilityLabel("站内播放")
        .accessibilityIdentifier("wiki-play-button")
    }

    // MARK: playing 态（M2 状态B）

    /// 原位换入播放器（与封面同一 16:9 框，autoplay 由 playerURL 参数承载）；
    /// 导航结果上抛 → 纯函数判定转 unavailable（PR4.4：仅自 playing）
    private func playingStage(bvid: String) -> some View {
        BilibiliPlayerView(
            bvid: bvid,
            onOutcome: { outcome in
                if VideoPlaybackLogic.shouldBecomeUnavailable(outcome: outcome) {
                    phase = .unavailable
                } else {
                    playerArrived = true
                }
            },
            onOpenExternal: { url in linkOpener.open(url) }
        )
        .aspectRatio(Design.Metrics.playAreaAspect, contentMode: .fit)
        .overlay {
            if !playerArrived {
                coverCanvas.overlay { playerSpinner }
            }
        }
        .clipShape(playAreaShape)
    }

    /// 与播放键同一个圆：点下去原位变成转圈
    private var playerSpinner: some View {
        ProgressView()
            .controlSize(.small)
            .environment(\.colorScheme, .dark)
            .frame(width: Design.Metrics.playButtonSize, height: Design.Metrics.playButtonSize)
            .background(Circle().fill(Design.Palette.playButtonScrim))
            .accessibilityLabel("正在打开播放器")
    }

    // MARK: unavailable 态（M2 状态C）

    /// 有 cover：封面 + 黑 40% 压暗 + 文案 + 「在 B 站打开」（次要样式；
    /// 点击只开浏览器不变态，PR4.5）
    private var unavailableStage: some View {
        coverCanvas
            .overlay { Design.Palette.unavailableScrim }
            .overlay {
                VStack(spacing: Design.Spacing.md) {
                    unavailableText
                    openInBilibiliButton
                }
            }
            .clipShape(playAreaShape)
    }

    /// 无 cover（W2）：胶囊行内文案替换形态 + 同款按钮（无封面可压暗）
    private var unavailableCapsule: some View {
        capsuleRow {
            unavailableText
            openInBilibiliCapsuleButton
        }
    }

    private var unavailableText: some View {
        Text("该视频不支持站内播放")
            .font(Design.Font.unavailableText)
            .foregroundStyle(Design.Palette.inkSecondary)
    }

    // MARK: degraded 态（US4.2）

    /// 退化胶囊（M2）：站点图标 + 「在 B 站打开」；点击开浏览器不变态（PR4.5）
    private var degradedRow: some View {
        capsuleRow {
            openInBilibiliCapsuleButton
        }
    }

    // MARK: 无 cover 可播条目（M2：不占 16:9 的单行胶囊）

    private var playableCapsule: some View {
        capsuleRow {
            Button("在 Curator 中播放") {
                startPlaying()
            }
            .buttonStyle(Design.LinkButtonStyle())
            .accessibilityIdentifier("wiki-play-capsule-button")
        }
    }

    // MARK: 私有件

    /// 单行胶囊骨架：站点图标 + 尾随内容（degraded / 无 cover 可播 / 无 cover 不可用共用）
    private func capsuleRow(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: Design.Spacing.sm) {
            SiteLogoView(host: pageHost)
            content()
            Spacer(minLength: 0)
        }
    }

    /// 「在 B 站打开」有 cover 形态（M2 状态C）：系统玻璃次按钮
    private var openInBilibiliButton: some View {
        Design.GlassButton("在 B 站打开") { openOriginalLink() }
            .accessibilityIdentifier("wiki-play-open-external")
    }

    /// 「在 B 站打开」胶囊形态（与行内文案同密度，M2「直接呈现单行」口径）
    private var openInBilibiliCapsuleButton: some View {
        Button("在 B 站打开") { openOriginalLink() }
            .buttonStyle(Design.LinkButtonStyle())
            .accessibilityIdentifier("wiki-play-open-external-capsule")
    }

    /// 复用既有打开原链动作（LinkOpener 注入，PR4.5：只开浏览器不变态）
    private func openOriginalLink() {
        if let pageURL {
            linkOpener.open(pageURL)
        }
    }

    /// 点击播放键 → playing（bvid 现场解析自 videoSupport，不缓存——条目 url 变更后重判）
    private func startPlaying() {
        guard case let .playable(bvid) = VideoPlaybackLogic.videoSupport(from: url) else { return }
        playerArrived = false
        phase = .playing(bvid: bvid)
    }

    private static func initialPhase(url: String?) -> PlaybackPhase {
        switch VideoPlaybackLogic.videoSupport(from: url) {
        case .playable: .cover
        case .degraded: .degraded
        case .hidden: .hidden
        }
    }

    private var pageURL: URL? {
        url.flatMap(URL.init(string:))
    }

    private var pageHost: String? {
        pageURL?.host
    }

    private var coverURL: URL? {
        cover.flatMap(URL.init(string:))
    }

    private var playAreaShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Design.Radius.lg, style: .continuous)
    }
}
