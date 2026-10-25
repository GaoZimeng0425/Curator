import SwiftUI

/// 画廊卡片:方片 + 名称/热度/日期,一句话(两行),标签(最多 2 + N)。
/// 悬停描边,选中琥珀描边,状态在方片右下角圆点。
struct ProjectCard: View {
    let project: Project
    let state: ProjectState?
    let selected: Bool

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ProjectAvatar(
                    project: project,
                    size: 44,
                    status: state?.status
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if state?.favorite == true {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Design.starColor)
                        }
                        scoreView
                        Spacer(minLength: 0)
                        Text(project.entries.last?.collectedLabel ?? "")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            Text(project.oneLiner ?? project.tagline ?? " ")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(minHeight: 40, alignment: .top)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(project.tags.prefix(2), id: \.self) { tag in
                    Text(tag)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .foregroundStyle(.secondary)
                        .background(.quaternary, in: Capsule())
                }
                if project.tags.count > 2 {
                    Text("+\(project.tags.count - 2)")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
                if project.sources.count > 1 {
                    MultiSourceDots(sources: project.sources)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(strokeColor, lineWidth: selected ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { hovering = $0 }
        .help(project.primaryURL)
    }

    private var strokeColor: Color {
        if selected { Design.accent }
        else if hovering { Color(nsColor: .separatorColor) }
        else { Color(nsColor: .separatorColor).opacity(0.5) }
    }

    @ViewBuilder
    private var scoreView: some View {
        if let star = project.starDisplay {
            HStack(spacing: 2) {
                Image(systemName: "star.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(Design.starColor)
                Text(star)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } else if let votes = project.votes {
            HStack(spacing: 2) {
                Image(systemName: "bolt")
                    .font(.system(size: 9))
                    .foregroundStyle(Design.starColor)
                Text("\(votes)")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }
}
