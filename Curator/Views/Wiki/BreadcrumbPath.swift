import SwiftUI

// MARK: - 面包屑（系统字、次级灰；各段可点，末段主色；› 分隔）

struct BreadcrumbPath: View {
    @Environment(WikiLibrary.self) private var library
    let item: WikiItem

    private var directory: String {
        (item.path as NSString).deletingLastPathComponent
    }

    private var components: [String] {
        directory.split(separator: "/").map(String.init)
    }

    var body: some View {
        HStack(spacing: Design.Spacing.xs) {
            segmentButton("全部", scope: .all, isLast: isRoot || isInbox == false && components.isEmpty)
            if isInbox {
                separator
                segmentButton("待整理", scope: .inbox, isLast: true)
            } else if !components.isEmpty {
                ForEach(Array(components.enumerated()), id: \.offset) { index, component in
                    separator
                    segmentButton(
                        component,
                        scope: .directory(components[...index].joined(separator: "/")),
                        isLast: index == components.count - 1
                    )
                }
            }
        }
        .lineLimit(1)
        .accessibilityIdentifier("wiki-breadcrumb")
    }

    private var isInbox: Bool {
        directory == "_inbox"
    }

    private var isRoot: Bool {
        directory.isEmpty
    }

    private var separator: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: Design.Metrics.chevronSize, weight: .semibold))
            .foregroundStyle(Design.Palette.inkTertiary)
    }

    private func segmentButton(_ label: String, scope: WikiQuery.Scope, isLast: Bool) -> some View {
        Button {
            library.scope = scope
        } label: {
            Text(label)
                .foregroundStyle(isLast ? Design.Palette.ink : Design.Palette.inkSecondary)
                .padding(.vertical, Design.Spacing.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("筛选 \(label)")
        .accessibilityIdentifier("wiki-breadcrumb-\(label)")
    }
}
