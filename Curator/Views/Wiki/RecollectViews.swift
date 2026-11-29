import SwiftUI

// MARK: - 重新收集（没正文的条目补正文：详情页空态按钮 + 右键 / 菜单栏入口）

//
// 2026-11-27 用户追加：「我希望可以加一个按钮, 重新收集, 这样没有正文的 url 可以重新收集」。
// 落位（用户选定 B + C）：详情页正文为空时在原地出按钮；中栏右键菜单与菜单栏「条目」菜单各加一项。
// 口径与 WikiCaptureService.recollect 一致：只补空缺，不覆盖用户改过的字段。

/// 右键菜单 / 「条目」菜单里的「重新收集」：只对「正文为空、且这类页面本来就会抓正文」的条目出现。
enum RecollectAction {
    static func isAvailable(for item: WikiItem) -> Bool {
        guard item.body.isEmpty, let url = item.url.flatMap(URL.init(string:)) else { return false }
        return ArticleExtractorLogic.shouldExtract(url)
    }

    /// 菜单里静默执行：正文补上后条目就地更新；没抓到也不弹窗（详情页的空态会说明原因）。
    @MainActor
    static func run(_ item: WikiItem, capture: WikiCaptureService) {
        Task { _ = try? await capture.recollect(id: item.id) }
    }

    @ViewBuilder
    static func menuItem(for item: WikiItem, capture: WikiCaptureService) -> some View {
        if isAvailable(for: item) {
            Button("重新收集") {
                run(item, capture: capture)
            }
        }
    }
}

/// 详情页正文为空时的空态：说明为什么空，给「重新收集」按钮，进行中与失败就地反馈。
struct RecollectEmptyState: View {
    @Environment(WikiCaptureService.self) private var capture
    let item: WikiItem
    @State private var state: State = .idle

    private enum State: Equatable {
        case idle, running, failed
    }

    var body: some View {
        HStack(alignment: .center, spacing: Design.Spacing.md) {
            VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                Text(state == .failed ? "没抓到正文" : "这条还没有正文")
                    .font(Design.Font.rowTitle)
                    .foregroundStyle(Design.Palette.ink)
                Text(state == .failed ? "页面需要登录，或者已经下线。可以稍后再试。" : "收录时只存下了标题和链接，正文没有抓到。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            Spacer(minLength: Design.Spacing.md)
            Design.GlassButton(state == .failed ? "再试一次" : "重新收集", prominent: true) {
                Task { await run() }
            }
            .disabled(state == .running)
            .overlay {
                if state == .running {
                    ProgressView().controlSize(.small)
                }
            }
            .accessibilityIdentifier("wiki-recollect")
        }
        .padding(.vertical, Design.Spacing.lg)
    }

    private func run() async {
        state = .running
        // 补上后条目就地更新，这块空态自然消失；没补上留在原地说明原因
        switch try? await capture.recollect(id: item.id) {
        case .bodyFilled?, .keptBody?: state = .idle
        case .bodyUnavailable?, .notExtractable?, nil: state = .failed
        }
    }
}
