import Foundation

// MARK: - Dia 收藏夹（Chromium 标准书签文件；批量收录来源）

//
// Dia 的「收藏夹」主体不是原生 pinned（2026-11-27 本机仅 10 个），而是 Chromium 标准
// 书签文件里从 Arc 迁来的那批：763 条 / 70 个文件夹，顶层文件夹名 = 原 Space 名。
// 路径 ~/Library/Application Support/Dia/User Data/<Chromium profile>/Bookmarks，纯 JSON；
// Curator 非沙盒，直读无需授权，也不依赖 Dia 在运行。
// Dia 升级可能改格式——单个文件解析失败只让那一份数据缺席并如实报出，不影响实时 tab。

nonisolated struct BookmarkNode: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    /// 所属文件夹路径（从顶层文件夹到直接父级；顶层直属的书签为空）
    var path: [String]
    var depth: Int
    /// nil = 文件夹
    var url: String?
    var children: [BookmarkNode] = []

    var isFolder: Bool {
        url == nil
    }

    var sourceTag: String {
        ImportSourceTag.bookmark(path: path)
    }

    var candidate: ImportCandidate? {
        guard let url else { return nil }
        return ImportCandidate(id: id, title: title, url: url, sourceTag: sourceTag)
    }

    /// 深度优先摊平全部文件夹（含自身；空文件夹不算——没有可收的内容，不成来源）
    var allFolders: [BookmarkNode] {
        let own: [BookmarkNode] = isFolder && !allBookmarks.isEmpty ? [self] : []
        return own + children.flatMap(\.allFolders)
    }

    /// 子树内全部书签（自身是书签时含自身）
    var allBookmarks: [BookmarkNode] {
        let own: [BookmarkNode] = isFolder ? [] : [self]
        return own + children.flatMap(\.allBookmarks)
    }
}

nonisolated struct DiaBookmarkLibrary: Equatable, Sendable {
    /// 顶层节点（文件夹或直属书签），按 Chromium profile 目录名排序
    var roots: [BookmarkNode]
    /// 解析失败的 Chromium profile 目录名
    var unreadable: [String]
}

nonisolated enum DiaBookmarks {
    static func userDataDirectory(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appending(path: "Library/Application Support/Dia/User Data", directoryHint: .isDirectory)
    }

    /// 读全部 Chromium profile 的书签；哪份文件坏了只记入 unreadable，其余照常。
    static func load(from userDataDirectory: URL = userDataDirectory()) -> DiaBookmarkLibrary {
        let fileManager = FileManager.default
        let directories = (try? fileManager.contentsOfDirectory(
            at: userDataDirectory,
            includingPropertiesForKeys: [.isDirectoryKey]
        )) ?? []
        var roots: [BookmarkNode] = []
        var unreadable: [String] = []
        for directory in directories.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let file = directory.appending(path: "Bookmarks")
            guard fileManager.fileExists(atPath: file.path), let data = try? Data(contentsOf: file) else { continue }
            do {
                roots += try parse(json: data, profileKey: directory.lastPathComponent)
            } catch {
                unreadable.append(directory.lastPathComponent)
            }
        }
        return DiaBookmarkLibrary(roots: roots, unreadable: unreadable)
    }

    /// 解析一份 Bookmarks JSON。节点 id 只在单份文件内唯一——前面冠上 profile 目录名防撞。
    static func parse(json: Data, profileKey: String) throws -> [BookmarkNode] {
        // 不是合法 JSON、不是字典、没有 roots：一律算 malformed（调用方只认这一个错）
        let object = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any]
        guard
            let object,
            let roots = object["roots"] as? [String: Any]
        else { throw DiaBookmarkError.malformed }

        var result = children(of: roots["bookmark_bar"], key: profileKey, path: [], depth: 0)
        // 「其他书签」「移动设备书签」是各自独立的根：套一层同名文件夹，与书签栏的顶层区分
        for (rootKey, title) in [("other", "其他书签"), ("synced", "移动设备书签")] {
            let nested = children(of: roots[rootKey], key: profileKey, path: [title], depth: 1)
            if !nested.isEmpty {
                result.append(BookmarkNode(id: "\(profileKey)#root/\(rootKey)", title: title, path: [title], depth: 0, url: nil, children: nested))
            }
        }
        return result
    }

    private static func children(of raw: Any?, key: String, path: [String], depth: Int) -> [BookmarkNode] {
        guard let dictionary = raw as? [String: Any], let list = dictionary["children"] as? [Any] else { return [] }
        return list.compactMap { node($0, key: key, path: path, depth: depth) }
    }

    private static func node(_ raw: Any, key: String, path: [String], depth: Int) -> BookmarkNode? {
        guard let dictionary = raw as? [String: Any] else { return nil }
        let title = clean((dictionary["name"] as? String) ?? "")
        let nodeID = (dictionary["id"] as? String) ?? (dictionary["guid"] as? String) ?? "\(path.joined(separator: "/"))/\(title)"
        if let url = dictionary["url"] as? String {
            return BookmarkNode(id: "\(key)#\(nodeID)", title: title, path: path, depth: depth, url: url)
        }
        // 文件夹自身名字进 path：它的子节点以「父路径 + 本文件夹」为所属路径
        let childPath = path + [title]
        return BookmarkNode(
            id: "\(key)#\(nodeID)",
            title: title,
            path: path,
            depth: depth,
            url: nil,
            children: children(of: dictionary, key: key, path: childPath, depth: depth + 1)
        )
    }

    private static func clean(_ title: String) -> String {
        title
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}

nonisolated enum DiaBookmarkError: Error, Equatable {
    case malformed
}
