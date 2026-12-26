import SwiftUI

// MARK: - 重新收集（没正文的条目补正文：详情页空态按钮 + 右键 / 菜单栏入口）

//
// 2026-11-27 用户追加：「我希望可以加一个按钮, 重新收集, 这样没有正文的 url 可以重新收集」。
// 落位（用户选定 B + C）：详情页正文为空时在原地出按钮；中栏右键菜单与菜单栏「条目」菜单各加一项。
// 口径与 WikiCaptureService.recollect 一致：元数据只补空缺，不覆盖用户改过的字段。
// 2026-12-26 用户：「已经有正文的可以重新拉取」——菜单里对所有会抓正文的网页都出；已有正文的只换抓来的原文，
// 抓到以后先弹窗问（BodyReplacementDialog）。
// 2026-12-26 用户：「现在没有loading 状态, 我都不知道是没生效还是失败了还是慢」——进行中、慢、没抓到
// 都要看得见，不管从哪个入口点的；状态按条目记在 WikiCaptureService.bodyFetches，各处读同一份。

/// 右键菜单 / 「条目」菜单里的「重新收集」：这类页面本来会抓正文的就出现（B 站视频不抓，不出）。
enum RecollectAction {
    static func isAvailable(for item: WikiItem) -> Bool {
        guard let url = item.url.flatMap(URL.init(string:)) else { return false }
        return ArticleExtractorLogic.shouldExtract(url)
    }

    /// 从菜单里点的：进行中看列表行 / 卡片 / 详情页，做完出一条提示（菜单收起后，点的人不一定在看这一条）
    @MainActor
    static func run(_ item: WikiItem, capture: WikiCaptureService, toast: ToastCenter) {
        Task {
            // 落盘失败会抛，原因已记在 bodyFetches 里，提示从那里取
            let outcome = try? await capture.recollect(id: item.id)
            let status = capture.bodyFetches[item.id]
            if let message = message(for: outcome, title: item.title, hadBody: !item.body.isEmpty, status: status) {
                toast.show(message)
            }
        }
    }

    /// 做完后的提示；nil = 不提示（已经在抓的那一次做完自己会提示；等用户点头的有弹窗）
    @MainActor
    static func message(
        for outcome: RecollectOutcome?,
        title: String,
        hadBody: Bool,
        status: BodyFetchStatus?
    ) -> ToastCenter.Message? {
        switch outcome {
        case .alreadyRunning?, .awaitingConfirmation?:
            return nil
        case .unchanged?:
            return ToastCenter.Message(style: .success, text: "正文没有变化：《\(title)》")
        case .bodyFilled?:
            return ToastCenter.Message(style: .success, text: "正文已补上：《\(title)》")
        case .keptBody?:
            return ToastCenter.Message(style: .success, text: "已有正文，没有改动：《\(title)》")
        case .notExtractable?:
            return ToastCenter.Message(style: .failure, text: "没抓到正文：《\(title)》", detail: "这类页面不抓正文。")
        case .bodyUnavailable?, nil:
            let reason = if case let .failed(failure) = status {
                failure.explanation
            } else {
                "这条已经不在资料库里，或者没有网页链接。"
            }
            return ToastCenter.Message(
                style: .failure,
                text: "没抓到正文：《\(title)》",
                detail: hadBody ? "\(reason)原来的正文没动。" : reason
            )
        }
    }

    @MainActor
    @ViewBuilder
    static func menuItem(for item: WikiItem, capture: WikiCaptureService, toast: ToastCenter) -> some View {
        if isAvailable(for: item) {
            let isFetching = capture.isFetchingBody(id: item.id)
            Button(isFetching ? "正在抓正文…" : "重新收集") {
                run(item, capture: capture, toast: toast)
            }
            .disabled(isFetching)
        }
    }
}

/// 详情页正文为空时：正在抓就出骨架；平时说明为什么空、没抓到说原因，给「重新收集」按钮。
struct RecollectEmptyState: View {
    @Environment(WikiCaptureService.self) private var capture
    let item: WikiItem

    var body: some View {
        if capture.isFetchingBody(id: item.id) {
            BodyFetchSkeleton(itemID: item.id)
        } else {
            explanation(failure: failure)
        }
    }

    private var failure: BodyFetchFailure? {
        if case let .failed(failure)? = capture.bodyFetches[item.id] {
            return failure
        }
        return nil
    }

    private func explanation(failure: BodyFetchFailure?) -> some View {
        HStack(alignment: .center, spacing: Design.Spacing.md) {
            VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                Text(failure == nil ? "这条还没有正文" : "没抓到正文")
                    .font(Design.Font.rowTitle)
                    .foregroundStyle(Design.Palette.ink)
                Text(failure?.explanation ?? "收录时只存下了标题和链接，正文没有抓到。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            Spacer(minLength: Design.Spacing.md)
            Design.GlassButton(failure == nil ? "重新收集" : "再试一次", prominent: true) {
                // 补上后条目就地更新，这块空态自然消失；没补上的原因从 bodyFetches 读
                Task { _ = try? await capture.recollect(id: item.id) }
            }
            .accessibilityIdentifier("wiki-recollect")
        }
        .padding(.vertical, Design.Spacing.lg)
    }
}

/// 详情页里已有的正文：重新抓的时候，会被换掉的那段原文换成骨架，顶部的摘要照旧；抓完或没抓到都换回来。
/// 单独成一个视图：抓取状态一变只重算正文这一块，不带着整页。
struct RefetchableBody<Page: View>: View {
    @Environment(WikiCaptureService.self) private var capture
    let item: WikiItem
    /// 平时显示的正文；空串 = 正文全在字段列表里了
    let markdown: String
    @ViewBuilder let page: (String) -> Page

    var body: some View {
        if capture.isFetchingBody(id: item.id) {
            let kept = BodySource.keptMarkdown(of: item.body)
            if !kept.isEmpty {
                page(kept)
            }
            BodyFetchSkeleton(itemID: item.id)
        } else if !markdown.isEmpty {
            page(markdown)
        }
    }
}

/// 正在抓正文：文章形骨架；抓得久了在下面补一句，免得以为卡住了
private struct BodyFetchSkeleton: View {
    @Environment(WikiCaptureService.self) private var capture
    let itemID: String
    @State private var isSlow = false

    var body: some View {
        let status = capture.bodyFetches[itemID]
        VStack(alignment: .leading, spacing: Design.Spacing.xl) {
            ArticleSkeletonView(label: "正在抓正文", accessibilityID: "wiki-recollect-progress")
            if isSlow {
                Text("这个网站比较慢，还在等。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .frame(maxWidth: Design.Metrics.detailMaxWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
        }
        .task(id: status) { await watchForSlowness(status) }
    }

    /// 从开始抓的时刻算起，不从打开这一页算起：切走再回来，慢的照样说慢
    private func watchForSlowness(_ status: BodyFetchStatus?) async {
        isSlow = false
        guard case let .fetching(since) = status else { return }
        let remaining = BodyFetchStatus.slowAfterSeconds - Date.now.timeIntervalSince(since)
        if remaining > 0 {
            try? await Task.sleep(for: .seconds(remaining))
        }
        isSlow = !Task.isCancelled
    }
}

/// 列表行 / 网格卡片里的那行小字：这条正在抓正文时换成转圈加「正在抓正文…」，平时照旧。
/// 单独成一个视图：状态一变只重算这一行小字，不带着整行 / 整张卡。
struct BodyFetchLine<Idle: View>: View {
    @Environment(WikiCaptureService.self) private var capture
    let itemID: String
    @ViewBuilder let idle: Idle

    var body: some View {
        if capture.isFetchingBody(id: itemID) {
            Text("正在抓正文…")
                .font(Design.Font.cardMeta)
                .foregroundStyle(Design.Palette.inkSecondary)
                .lineLimit(1)
                .padding(.leading, Design.Metrics.gridFooterLogoSize + Design.Spacing.sm)
                // 转圈叠在留出的空位上：行高只由字决定，出现和消失时版面不跳
                .overlay(alignment: .leading) {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: Design.Metrics.gridFooterLogoSize)
                }
        } else {
            idle
        }
    }
}

// MARK: - 换掉原文之前先问

/// 挂在主窗口上：抓到新正文时，用户可能已经在看别的条目，所以弹窗里写明是哪一条、原来和新的各多少字。
struct BodyReplacementDialog: ViewModifier {
    @Environment(WikiCaptureService.self) private var capture
    @Environment(ToastCenter.self) private var toastCenter
    @State private var shown: BodyReplacement?

    func body(content: Content) -> some View {
        content
            .onChange(of: capture.pendingReplacements.first?.id, initial: true) { showNext() }
            .onChange(of: shown?.id) { showNext() }
            .confirmationDialog(
                shown.map { "用新抓到的正文替换《\($0.title)》？" } ?? "替换正文？",
                isPresented: Binding(
                    get: { shown != nil },
                    set: {
                        if !$0 {
                            shown = nil
                        }
                    }
                ),
                titleVisibility: .visible,
                presenting: shown
            ) { replacement in
                Button("替换", role: .destructive) { confirm(replacement) }
                Button("保留原来的", role: .cancel) { capture.discardReplacement(id: replacement.id) }
            } message: { replacement in
                Text(Self.message(for: replacement))
            }
    }

    static func message(for replacement: BodyReplacement) -> String {
        let old = replacement.oldLength.formatted()
        let new = replacement.newLength.formatted()
        let kept = replacement.keepsSummary ? "顶部的摘要、标签和笔记不动" : "标签和笔记不动"
        return "原来 \(old) 字，新抓到 \(new) 字。\(kept)；换掉的原文不另存。"
    }

    /// 一次只问一条；上一个弹窗收完再出下一个（正在收起时再弹，系统会吞掉）
    private func showNext() {
        guard shown == nil, !capture.pendingReplacements.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if shown == nil {
                shown = capture.pendingReplacements.first
            }
        }
    }

    private func confirm(_ replacement: BodyReplacement) {
        do {
            if try capture.confirmReplacement(id: replacement.id) {
                toastCenter.show(ToastCenter.Message(style: .success, text: "正文已替换：《\(replacement.title)》"))
            }
        } catch {
            toastCenter.show(ToastCenter.Message(
                style: .failure,
                text: "正文没能替换：《\(replacement.title)》",
                detail: error.localizedDescription
            ))
        }
    }
}
