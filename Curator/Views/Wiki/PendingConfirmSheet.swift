import SwiftUI

// MARK: - 待确认清单（agent 提议的归位，你逐条拍板）

//
// 「高置信 agent 自己 move，拿不准的 propose」——这里是拍板的地方。
// 采纳 = 真 move；否决 = 不动文件，仅移除建议。全部采纳 = 一键清空。
// 视觉与列表同构：满宽平铺行、hover 只改整行 tint，不再做卡片套卡片。

struct PendingConfirmSheet: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss

    /// 采纳失败走系统弹窗（原 toast 的错误分支）
    @State private var adoptErrorText: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(Design.Palette.hairline)
                .frame(height: Design.Metrics.hairlineWidth)
            content
        }
        .frame(minWidth: Design.Metrics.sheetMinWidth, minHeight: Design.Metrics.sheetMinHeight)
        .background(Design.Palette.background)
        .alert(
            "采纳失败",
            isPresented: Binding(
                get: { adoptErrorText != nil },
                set: {
                    if !$0 {
                        adoptErrorText = nil
                    }
                }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(adoptErrorText ?? "")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Design.Spacing.md) {
            VStack(alignment: .leading, spacing: Design.Metrics.captureHeaderSpacing) {
                HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
                    Text("待确认")
                        .font(Design.Font.sheetTitle)
                        .foregroundStyle(Design.Palette.ink)
                    Text("\(library.pendingProposals.count) 条")
                        .font(Design.Font.monoCaption)
                        .foregroundStyle(library.pendingProposals.isEmpty ? Design.Palette.inkTertiary : Design.Palette.accent)
                }
                Text("agent 拿不准的归位，等你逐条拍板。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
            }
            Spacer(minLength: Design.Spacing.md)
            Button("全部采纳", action: adoptAll)
                .buttonStyle(Design.PrimaryButtonStyle())
                .disabled(library.pendingProposals.isEmpty)
                .accessibilityIdentifier("wiki-adopt-all")
            Button("完成") { dismiss() }
                .buttonStyle(Design.QuietButtonStyle())
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("wiki-pending-done")
        }
        .padding(.horizontal, Design.Spacing.xl)
        .padding(.vertical, Design.Spacing.lg)
        .background(Design.Palette.sidebar)
    }

    @ViewBuilder
    private var content: some View {
        if library.pendingProposals.isEmpty {
            VStack(spacing: Design.Spacing.md) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: Design.Metrics.emptyIconSize, weight: .light))
                    .foregroundStyle(Design.Palette.statusUsing)
                Text("没有待确认的建议")
                    .font(Design.Font.rowTitle)
                    .foregroundStyle(Design.Palette.ink)
                Text("agent 高置信的已经归位了；拿不准的会出现在这里。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(Design.Spacing.xl)
            .accessibilityIdentifier("wiki-pending-empty")
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(library.pendingProposals, id: \.id) { proposal in
                        ProposalRow(proposal: proposal) { adoptErrorText = $0 }
                    }
                }
                .padding(.horizontal, Design.Spacing.xl)
                .padding(.vertical, Design.Spacing.md)
            }
            .accessibilityIdentifier("wiki-pending-list")
        }
    }

    /// 一键采纳：成功静默（建议行消失即反馈），失败弹系统 alert。
    private func adoptAll() {
        let result = library.adoptAllProposals()
        if result.failed > 0 {
            adoptErrorText = "已归位 \(result.applied) 条，\(result.failed) 条失败"
        }
        dismiss()
    }
}

// MARK: - 建议行（平铺满宽；采纳/否决各自独立命中）

private struct ProposalRow: View {
    @Environment(WikiLibrary.self) private var library
    @State private var hovering = false

    let proposal: Proposal
    let onFailure: (String) -> Void

    private var whatItem: WikiItem? {
        library.item(id: proposal.id)
    }

    private var monogram: String {
        let source = whatItem?.url.flatMap { URL(string: $0)?.host } ?? whatItem?.title ?? proposal.id
        return source.first.map { String($0).uppercased() } ?? "?"
    }

    private var destination: String {
        proposal.destDir.isEmpty ? "根目录" : proposal.destDir
    }

    var body: some View {
        HStack(alignment: .center, spacing: Design.Spacing.md) {
            Text(monogram)
                .font(Design.Font.rowMonogram)
                .foregroundStyle(Design.Palette.inkTertiary)
                .frame(width: Design.Metrics.proposalMonogramSize, alignment: .leading)

            VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                Text(whatItem?.title ?? "《\(proposal.id)》（已删除）")
                    .font(Design.Font.rowTitle)
                    .foregroundStyle(Design.Palette.ink)
                    .lineLimit(1)
                HStack(spacing: Design.Spacing.sm) {
                    Text("→ \(destination)")
                        .font(Design.Font.monoCaption)
                        .foregroundStyle(Design.Palette.accent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !proposal.reason.isEmpty {
                        Text("· \(proposal.reason)")
                            .font(Design.Font.caption)
                            .foregroundStyle(Design.Palette.inkTertiary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: Design.Spacing.sm)

            Button(action: reject) {
                Image(systemName: "xmark")
                    .font(.system(size: Design.Metrics.proposalIconSize, weight: .semibold))
                    .foregroundStyle(Design.Palette.inkSecondary)
                    .frame(width: Design.Metrics.proposalActionSize, height: Design.Metrics.proposalActionSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("否决（不动文件）")
            .accessibilityLabel("否决 \(whatItem?.title ?? proposal.id)")
            .accessibilityIdentifier("wiki-proposal-reject-\(proposal.id)")

            Button(action: adopt) {
                Image(systemName: "checkmark")
                    .font(.system(size: Design.Metrics.proposalIconSize, weight: .bold))
                    .foregroundStyle(Design.Palette.accent)
                    .frame(width: Design.Metrics.proposalActionSize, height: Design.Metrics.proposalActionSize)
                    .background(
                        RoundedRectangle(cornerRadius: Design.Radius.sm, style: .continuous)
                            .fill(Design.Palette.accent.opacity(Design.Metrics.statusFillOpacity))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("采纳（归位）")
            .accessibilityLabel("采纳 \(whatItem?.title ?? proposal.id)")
            .accessibilityIdentifier("wiki-proposal-adopt-\(proposal.id)")
        }
        .padding(.horizontal, Design.Spacing.md)
        .padding(.vertical, Design.Spacing.sm)
        .frame(minHeight: Design.Metrics.proposalRowMinHeight)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.row, style: .continuous)
                .fill(hovering ? Design.Palette.hover : .clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wiki-proposal-row-\(proposal.id)")
    }

    /// 采纳成功静默（行消失即反馈），失败上抛给浮层弹 alert。
    private func adopt() {
        do {
            _ = try library.adoptProposal(proposal)
        } catch {
            onFailure("采纳失败：\(error.localizedDescription)")
        }
    }

    private func reject() {
        library.rejectProposal(proposal)
    }
}
