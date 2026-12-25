import Foundation

// MARK: - MCP 的目录工具（tree）

//
// 2026-12-25 用户裁决：看全库的目录和打开某个目录是同一件事、只是层级不同，所以是一个工具加 dir 参数，
// 不另设 list_dir。什么时候用它、什么时候用 search，见 AgentManual「怎么找东西」。

extension WikiMCPTools {
    /// 不带 dir = 全库的目录与条数；带 dir = 打开那个目录：子目录，加上直接放在里面的条目（按页）
    static func tree(_ args: [String: Any], in library: WikiLibrary) -> (String, Bool) {
        let requested = (args["dir"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let dir = WikiSlug.sanitizedDirectory(requested) else {
            return ("invalid_params: dir 不合法「\(requested)」——写相对资料库根的目录，如 开发/数据库", true)
        }
        return dir.isEmpty ? wholeTree(in: library) : openDirectory(dir, offset: pageOffset(args), in: library)
    }

    private static func wholeTree(in library: WikiLibrary) -> (String, Bool) {
        var lines = ["资料库目录树（每目录条目数，含子目录）："]
        lines.append("- _inbox/（待整理） — \(library.inboxCount) 条")
        if library.tree.isEmpty {
            lines.append("（暂无已归位的分层目录）")
        } else {
            render(library.tree, depth: 0, into: &lines)
            lines.append("看某个目录里有哪些条目：tree 带上 dir，写从根开始的完整路径（如 开发/数据库）。")
        }
        return (lines.joined(separator: "\n"), false)
    }

    private static func openDirectory(_ dir: String, offset requested: Int, in library: WikiLibrary) -> (String, Bool) {
        let inside = library.items.filter { WikiQuery.directoryMatches($0.path, directory: dir) }
        guard !inside.isEmpty else {
            return dir == "_inbox"
                ? ("待整理为空 ✓（_inbox 无条目）", false)
                : ("not_found: 没有目录「\(dir)」，或里面没有条目。tree 不带 dir 可看全部目录", true)
        }
        let children = node(at: dir, in: library.tree)?.children ?? []
        // 没有子目录时，里面的全部条目就是这一层的（_inbox 不入目录树，也走这里）
        let direct = children.isEmpty ? inside : inside.filter { ($0.path as NSString).deletingLastPathComponent == dir }

        var lines = ["\(dir)/ — \(inside.count) 条\(children.isEmpty ? "" : "（含子目录）")："]
        render(children, depth: 0, into: &lines)
        if direct.isEmpty {
            lines.append("这一层没有直接放条目，请打开上面的子目录（dir 写完整路径，如 \(children[0].path)）。")
        } else {
            if !children.isEmpty {
                lines.append("直接放在这一层的 \(direct.count) 条：")
            }
            let offset = min(requested, direct.count)
            let page = direct.dropFirst(offset).prefix(pageSize)
            lines.append(contentsOf: page.map { item in
                let summary = oneLiner(item)
                return "- `\(item.id)` · **\(item.title)**\(summary.isEmpty ? "" : " — \(summary)")"
            })
            if let hint = pageHint(offset: offset, shown: page.count, total: direct.count) {
                lines.append(hint)
            }
        }
        return (lines.joined(separator: "\n"), false)
    }

    private static func node(at dir: String, in nodes: [WikiTree.Node]) -> WikiTree.Node? {
        for node in nodes {
            if node.path == dir {
                return node
            }
            if dir.hasPrefix(node.path + "/") {
                return self.node(at: dir, in: node.children)
            }
        }
        return nil
    }

    private static func render(_ nodes: [WikiTree.Node], depth: Int, into lines: inout [String]) {
        let indent = String(repeating: "  ", count: depth + 1)
        for node in nodes {
            lines.append("\(indent)- \(node.name)/ — \(node.count) 条")
            render(node.children, depth: depth + 1, into: &lines)
        }
    }
}
