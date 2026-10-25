import SwiftUI

/// 收件箱队列行:与画廊卡片同级的大排版。未读 = 琥珀点 + 半粗标题;
/// 已读 = 点消失、标题转常规(行留在列表里,下次进入才移除)。
struct ProjectRow: View {
    let project: Project
    let state: ProjectState?
    var unread: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Circle()
                .fill(Design.accent)
                .frame(width: 7, height: 7)
                .opacity(unread ? 1 : 0)
                .frame(width: 10)
            ProjectAvatar(
                project: project,
                size: 40,
                status: state?.status
            )
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(project.name)
                        .font(.system(size: 15, weight: unread ? .semibold : .regular))
                        .lineLimit(1)
                    if state?.favorite == true {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Design.starColor)
                    }
                    if project.sources.count > 1 {
                        MultiSourceDots(sources: project.sources)
                    }
                    Spacer(minLength: 10)
                    scoreView
                    Text(project.entries.last?.collectedLabel ?? "")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }
                Text(project.oneLiner ?? project.tagline ?? " ")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    ForEach(project.tags.prefix(3), id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 11))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .foregroundStyle(.secondary)
                            .background(.quaternary, in: Capsule())
                    }
                    if project.tags.count > 3 {
                        Text("+\(project.tags.count - 3)")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            LinkOpener.open(project.primaryURL)
        }
        .help(project.primaryURL)
    }

    @ViewBuilder
    private var scoreView: some View {
        if let star = project.starDisplay {
            HStack(spacing: 2) {
                Image(systemName: "star.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(Design.starColor)
                Text(star)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } else if let votes = project.votes {
            HStack(spacing: 2) {
                Image(systemName: "bolt")
                    .font(.system(size: 10))
                    .foregroundStyle(Design.starColor)
                Text("\(votes)")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }
}
