import Foundation
import Observation

// MARK: - 资料库运行时（文件树事实来源）

//
// 单一职责：对 UI 暴露有序条目标量 + 全套增删改；所有落盘经 FileStore（原子写）。
// 外部改动（agent 归位）靠 `refresh()` 拉齐——窗口激活 + 2s 轮询由场景层驱动。

@Observable
@MainActor
final class WikiLibrary {
    private(set) var root: URL
    private var fileStore: FileStore

    /// 全部条目（created 倒序）。UI 不直接排序/过滤，走 WikiQuery。
    private(set) var items: [WikiItem] = []
    /// 上次扫描失败的文件（相对路径 → 原因）；侧栏底部如实呈现，不静默。
    private(set) var failures: [(path: String, reason: String)] = []
    /// 首次扫描是否已完成（驱动列表 loading 态；空态只在 loaded 后呈现）。
    private(set) var hasLoaded = false

    var scope: WikiQuery.Scope = .all
    var query: String = ""
    var selectedID: String?

    nonisolated static let rootDefaultsKey = "wikiRootPath"

    nonisolated static var defaultRoot: URL {
        if let saved = UserDefaults.standard.string(forKey: rootDefaultsKey), !saved.isEmpty {
            return URL(fileURLWithPath: saved, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Curator", directoryHint: .isDirectory)
    }

    init(root: URL = WikiLibrary.defaultRoot) {
        self.root = root
        fileStore = FileStore(root: root)
        try? fileStore.ensureLayout()
        // 不在 init 里同步扫描——761+ 条注入落在首帧 NSTableView 布局期会触发重入警告；
        // 首帧后由场景层（150ms）或 --curator-dump-stats 显式调用 refresh()。
    }

    // MARK: 读

    func refresh() {
        let result = fileStore.scan()
        // 内容无变化不替换 items——避免每个轮询周期都触发 NSTableView 全量重载（重入警告/性能）
        if result.items != items {
            items = result.items
        }
        failures = result.failures
        hasLoaded = true
        if let selectedID, items.contains(where: { $0.id == selectedID }) == false {
            self.selectedID = nil
        }
    }

    func changeRoot(_ url: URL) {
        root = url
        UserDefaults.standard.set(url.path, forKey: Self.rootDefaultsKey)
        fileStore = FileStore(root: url)
        try? fileStore.ensureLayout()
        selectedID = nil
        refresh()
    }

    func item(id: String) -> WikiItem? {
        items.first { $0.id == id }
    }

    /// 条目的原始文件内容（frontmatter+正文原文）；MCP get 直接回吐 agent。
    func rawText(id: String) throws -> String? {
        guard let item = item(id: id) else { return nil }
        let url = root.appending(path: item.path)
        return try String(contentsOf: url, encoding: .utf8)
    }

    var selection: WikiItem? {
        selectedID.flatMap(item(id:))
    }

    var filtered: [WikiItem] {
        WikiQuery.filtered(items, scope: scope, query: query)
    }

    var tree: [WikiTree.Node] {
        WikiTree.build(from: items)
    }

    var topTags: [(tag: String, count: Int)] {
        WikiQuery.topTags(items, limit: 12)
    }

    var allTagCounts: [(tag: String, count: Int)] {
        WikiQuery.tagCounts(items)
    }

    var inboxCount: Int {
        WikiQuery.inboxCount(items)
    }

    var starredCount: Int {
        WikiQuery.starredCount(items)
    }

    var totalCount: Int {
        items.count
    }

    // MARK: 写（全部经 FileStore 原子落盘，随后就地更新内存投影）

    @discardableResult
    func create(_ draft: WikiItem, preferredDirectory dir: String? = "_inbox") throws -> WikiItem {
        let saved = try fileStore.create(draft, preferredDirectory: dir)
        items.insert(saved, at: 0)
        return saved
    }

    @discardableResult
    func update(_ item: WikiItem) throws -> WikiItem {
        let saved = try fileStore.update(item)
        if let index = items.firstIndex(where: { $0.id == saved.id }) {
            items[index] = saved
        }
        return saved
    }

    @discardableResult
    func toggleStar(id: String) throws -> WikiItem? {
        guard var item = item(id: id) else { return nil }
        item.starred.toggle()
        return try update(item)
    }

    /// 归位（agent/MCP 同径）：建目录+移动；返回更新后的条目。
    @discardableResult
    func move(id: String, toDirectory dir: String) throws -> WikiItem {
        guard let item = item(id: id) else { throw FileStoreError.notFound(id) }
        let moved = try fileStore.move(item, toDirectory: dir)
        refresh()
        return moved
    }

    /// 删除 = 移入废纸篓；选择自动收起。
    func delete(id: String) throws {
        guard let target = item(id: id) else { throw FileStoreError.notFound(id) }
        try fileStore.delete(target)
        if selectedID == id {
            selectedID = nil
        }
        items.removeAll { $0.id == id }
    }

    /// 文本类字段整体替换（失焦自动保存走这条）。
    func patch(
        id: String,
        title: String? = nil,
        description: String?? = nil,
        tags: [String]? = nil,
        note: String? = nil,
        body: String? = nil,
        starred: Bool? = nil
    ) throws -> WikiItem {
        guard var item = item(id: id) else { throw FileStoreError.notFound(id) }
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            item.title = title
        }
        if let description {
            item.description = description.flatMap { $0.isEmpty ? nil : $0 }
        }
        if let tags {
            item.tags = normalizedTags(tags)
        }
        if let note {
            item.note = note
        }
        if let body {
            item.body = body
        }
        if let starred {
            item.starred = starred
        }
        return try update(item)
    }

    private func normalizedTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// 按规范 key 判重（canonicalKey → id 恒定推导）。
    func find(canonicalKey: String) -> WikiItem? {
        item(id: WikiID.derive(from: canonicalKey))
    }
}
