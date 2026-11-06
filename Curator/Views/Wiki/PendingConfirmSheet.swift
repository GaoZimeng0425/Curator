import SwiftUI

// MARK: - 待确认清单（agent 提议的归位，你逐条拍板）

//
// 「高置信 agent 自己 move，拿不准的 propose」——这里是拍板的地方。
// 采纳 = 真 move；否决 = 不动文件，仅移除建议。全部采纳 = 一键清空。

struct PendingConfirmSheet: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("待确认 \(library.pendingProposals.count) 条")
                    .font(.headline)
                    .foregroundStyle(Design.Palette.ink)
                Spacer()
                Button("全部采纳") {
                    let result = library.adoptAllProposals()
                    toast.show("已归位 \(result.applied) 条\(result.failed > 0 ? "，\(result.failed) 条失败" : "")")
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(Design.Palette.accent)
                .disabled(library.pendingProposals.isEmpty)
                .accessibilityIdentifier("wiki-adopt-all")
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Design.Palette.sidebar)
            Rectangle().fill(Design.Palette.hairline).frame(height: 1)

            if library.pendingProposals.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(Design.Palette.statusUsing)
                    Text("没有待确认的建议")
                        .font(.body)
                        .foregroundStyle(Design.Palette.inkSecondary)
                    Text("agent 高置信的已经归位了；拿不准的会出现在这里")
                        .font(.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(library.pendingProposals, id: \.id) { proposal in
                            ProposalRow(proposal: proposal)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(minWidth: 520, minHeight: 420)
        .background(Design.Palette.background)
    }
}

// MARK: - 建议行

private struct ProposalRow: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(ToastCenter.self) private var toast
    @State private var hovering = false

    let proposal: Proposal

    private var host: String? {
        whatItem?.url.flatMap { URL(string: $0)?.host }
    }

    private var whatItem: WikiItem? {
        library.item(id: proposal.id)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            SiteLogoView(host: host, size: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(whatItem?.title ?? "《\(proposal.id)》（已删除）")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Design.Palette.ink)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("→ \(proposal.destDir)")
                        .font(Design.Font.monoCaption)
                        .foregroundStyle(Design.Palette.accent)
                        .lineLimit(1)
                    if !proposal.reason.isEmpty {
                        Text("· \(proposal.reason)")
                            .font(.caption)
                            .foregroundStyle(Design.Palette.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            Button {
                reject()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .foregroundStyle(Design.Palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .help("否决（不动文件）")
            .accessibilityIdentifier("wiki-proposal-reject-\(proposal.id)")

            Button {
                adopt()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Design.Palette.accent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .foregroundStyle(Design.Palette.badgeText)
            }
            .buttonStyle(.plain)
            .help("采纳（归位）")
            .accessibilityIdentifier("wiki-proposal-adopt-\(proposal.id)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                .fill(hovering ? Design.Palette.raisedHover : Design.Palette.raised)
                .overlay(
                    RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                        .stroke(Design.Palette.hairlineStrong, lineWidth: 1)
                )
        )
        .onHover { hovering = $0 }
    }

    private func adopt() {
        do {
            let moved = try library.adoptProposal(proposal)
            toast.show("已归位 → \(moved.path)")
        } catch {
            toast.show("采纳失败：\(error)")
        }
    }

    private func reject() {
        library.rejectProposal(proposal)
        toast.show("已否决，条目留在待整理")
    }
}
