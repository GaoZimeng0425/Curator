import SwiftUI

// MARK: - 来源目录的详情（B 站 / Dia 里的一条：与库里的条目是同一个详情组件，只多一个「收藏」）

//
// 2026-11-28 用户：「每个页可以点开详情」。2026-11-29 用户：「为什么收藏里的 B 站详情和 B 站里详情不一样啊」——
// 此前这里另写了一套（小标题、自己的字段列表、自己的封面），和库里的详情（WikiDetailView）排布、字号都不同。
// 现在直接用 WikiDetailView 的只读预览：页头（meta / 大标题 / 标签 / 正文·原文）、正文、播放区全是同一个组件；
// 页头右缘（库里放星标的位置）放「收藏」，已在库的换成「在资料库中查看」。
// 已在库的条目直接预览库里那一条（内容是真的）；没收藏的把来源条目投影成一条不在库里的条目，编号与收录后相同。
// 呈现：浮在网格右侧的浮层（与库里网格布局的详情浮层同一个 FloatingDetailPanel，见 WikiSceneView），
// 点卡片即展开、点网格空白或按 Esc 收起；内容不铺底色，透出浮层的系统材质。
// 2026-11-29 用户：「新的两个目录, 应该是 gird 样式, 不是单独的两列加固定详情的三栏布局」——此前是固定详情栏，已改。

struct SourceItemDetailView: View {
    @Environment(SourceBrowser.self) private var browser

    let item: SourceItem

    var body: some View {
        let libraryItem = browser.libraryItem(for: item)
        WikiDetailView(previewing: libraryItem ?? Self.previewItem(for: item)) {
            if let libraryItem {
                Design.GlassButton("在资料库中查看") {
                    browser.revealInLibrary(item)
                }
                .accessibilityIdentifier("source-detail-reveal")
            } else if browser.isCollecting {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("正在收藏")
            } else {
                Design.GlassButton("收藏", prominent: true) {
                    browser.collect([item])
                }
                .help("收进「待整理」，之后由 agent 归类")
                .accessibilityIdentifier("source-detail-collect")
            }
        }
        // 浮层自带系统材质：详情不铺底色、透出材质；也不往窗口工具栏挂库条目的那一组动作（与库里网格布局的详情浮层一致）
        .environment(\.detailInFloatingPanel, true)
        .environment(\.showsCaptureButton, false)
    }

    /// 来源条目 → 一条不在库里的条目：字段照收录后会落的那样（类型走同一套推断，标签是来源标签）
    private static func previewItem(for item: SourceItem) -> WikiItem {
        WikiItem(
            id: WikiID.derive(from: ImportCandidateRules.libraryKey(for: item.url)),
            title: item.title,
            url: item.url,
            site: item.host,
            type: CaptureTypeInference.infer(ImportCandidateRules.payload(for: item.candidate)),
            tags: [item.sourceTag],
            source: .sync,
            description: item.summary,
            cover: item.cover,
            author: item.author,
            duration: item.duration
        )
    }
}
