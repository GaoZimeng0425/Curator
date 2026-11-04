import Foundation

// MARK: - 目录树（侧栏用）

/// 从条目路径推导真实磁盘层级。`count` = 该目录（含子目录）下的条目数；
/// `_inbox` 不入树（侧栏单独呈现）；根目录直放的条目不入树。
nonisolated enum WikiTree {
    struct Node: Identifiable, Hashable {
        var name: String
        /// 相对根的目录路径（"" = 根）。
        var path: String
        var count: Int
        var children: [Node]
        var id: String {
            path
        }
    }

    static func build(from items: [WikiItem]) -> [Node] {
        let root = Builder(name: "", path: "")
        for item in items where !item.path.hasPrefix("_inbox/") {
            let parent = (item.path as NSString).deletingLastPathComponent
            guard parent != ".", !parent.isEmpty else { continue }
            let components = parent.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            var node = root
            var prefix = ""
            for component in components {
                prefix = prefix.isEmpty ? component : prefix + "/" + component
                if node.children[component] == nil {
                    node.children[component] = Builder(name: component, path: prefix)
                }
                node = node.children[component]!
                node.count += 1
            }
        }
        return freeze(root.children)
    }

    private final class Builder {
        var name: String
        var path: String
        var count = 0
        var children: [String: Builder] = [:]
        init(name: String, path: String) {
            self.name = name
            self.path = path
        }
    }

    private static func freeze(_ level: [String: Builder]) -> [Node] {
        level.values
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { builder in
                Node(
                    name: builder.name,
                    path: builder.path,
                    count: builder.count,
                    children: freeze(builder.children)
                )
            }
    }
}
