import SwiftUI

// MARK: - 侧栏：常驻入口 + 磁盘目录树 + 高频标签

//
// 全部 = 全部条目；待整理 = _inbox 未归档；星标 = starred；目录/标签 = 过滤。
// 分层由磁盘真实目录呈现；应用从不自动建分层（agent 经 MCP 归位）。

struct WikiSidebarView: View {
    @Environment(WikiLibrary.self) private var library

    var body: some View {
        List {
            Section {
                scopeRow(.all, title: "全部", symbol: "tray.full", count: library.totalCount)
                scopeRow(.starred, title: "星标", symbol: "star.fill", count: library.starredCount)
                scopeRow(.inbox, title: "待整理", symbol: "tray.and.arrow.down", count: library.inboxCount)
            }

            Section("目录") {
                let tree = library.tree
                if tree.isEmpty {
                    Text("还没有分层——让 agent 整理「待整理」即出现")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(tree) { node in
                        DirectoryNodeRow(node: node)
                    }
                }
            }

            Section("标签") {
                let tags = library.topTags
                if tags.isEmpty {
                    Text("暂无标签")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(tags, id: \.tag) { entry in
                        scopeRow(.tag(entry.tag), title: entry.tag, symbol: "tag", count: entry.count)
                    }
                }
            }

            if !library.failures.isEmpty {
                Section {
                    Label(
                        "\(library.failures.count) 个文件无法解析",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 300)
    }

    private func scopeRow(
        _ scope: WikiQuery.Scope,
        title: String,
        symbol: String,
        count: Int
    ) -> some View {
        Button {
            library.scope = scope
        } label: {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                Text("\(count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .background(
            library.scope == scope
                ? RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.quaternary)
                : nil
        )
        .accessibilityIdentifier("wiki-scope-\(title)")
    }
}

// MARK: - 目录节点（递归 DisclosureGroup）

private struct DirectoryNodeRow: View {
    @Environment(WikiLibrary.self) private var library
    let node: WikiTree.Node
    @State private var expanded = true

    var body: some View {
        if node.children.isEmpty {
            row
        } else {
            DisclosureGroup(isExpanded: $expanded) {
                ForEach(node.children) { child in
                    DirectoryNodeRow(node: child)
                }
            } label: {
                row
            }
        }
    }

    private var row: some View {
        Button {
            library.scope = .directory(node.path)
        } label: {
            HStack {
                Label(node.name, systemImage: "folder")
                    .lineLimit(1)
                Spacer()
                Text("\(node.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .background(
            library.scope == .directory(node.path)
                ? RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.quaternary)
                : nil
        )
        .accessibilityIdentifier("wiki-dir-\(node.path)")
    }
}
