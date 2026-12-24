import Foundation
import Observation

// MARK: - 资料库运行时（文件树事实来源）

//
// 单一职责：对 UI 暴露有序条目标量 + 全套增删改；所有落盘经 FileStore（原子写）。
// 资料库只经应用修改（界面 / MCP / 扩展收录都调本类），写后就地更新内存；
// `refresh()` 只在启动、切换根目录、手动重试时全量读盘——不轮询、不监听文件。

@Observable
@MainActor
final class WikiLibrary {
    private(set) var root: URL
    private var fileStore: FileStore

    /// 全部条目（created 倒序）。UI 不直接排序/过滤，走 WikiQuery。
    private(set) var items: [WikiItem] = []
    /// 上次扫描没进列表的文件（相对路径 → 原因：解析失败、与另一份编号重复）；侧栏底部如实呈现，不静默。
    private(set) var failures: [(path: String, reason: String)] = []
    /// 首次扫描是否已完成（驱动列表 loading 态；空态只在 loaded 后呈现）。
    private(set) var hasLoaded = false
    /// 数据版本：items 每次被真正改写 +1，用于视图层/查询层 memo 判失效
    private var version: UInt64 = 0
    /// 文件树 stat 指纹（路径+mtime+size）；无变化时整跳 refresh 的解析
    private var fingerprint: [DirectoryFingerprint.Key]?
    /// agent 提交的建议归位（待确认清单）；refresh() 时从磁盘拉齐
    private(set) var pendingProposals: [Proposal] = []
    /// Wiki 页（agent 写的综述，_wiki/；更新时间倒序）。2026-12-01 用户裁决，见 WikiPage.swift 头注
    private(set) var pages: [WikiPage] = []
    /// Wiki 范围里选中的那一页
    var selectedPageSlug: String?
    /// 知识图谱导航状态（2026-12-02）：当前 tab、Tab 2 中心节点与回退历史（永不自动替用户选中心）
    var graphTab: WikiGraphTab = .overview
    var graphFocus: WikiGraphFocus?
    var graphFocusHistory: [WikiGraphFocus] = []
    /// 图谱重算版本号：items 或 pages 任一变化即递增
    private(set) var graphRevision: UInt64 = 0

    /// 浏览范围（侧栏 / 标签菜单）。换范围后选中项跟上列表（2026-11-26 用户裁决），
    /// 见 reconcileSelectionWithList
    var scope: WikiQuery.Scope = .all {
        didSet {
            guard scope != oldValue else { return }
            reconcileSelectionWithList()
        }
    }

    var query: String = ""
    var selectedID: String?

    /// 刚写过资料库文件（GitHub 同步据此起倒计时，见 `noteWrite`）。默认 nil；
    /// 待确认清单在资料库外，动它不算写入
    var onWrite: (@MainActor () -> Void)?
    /// 资料库目录换了（GitHub 同步据此按新目录重看关联状态，见 `changeRoot`）。默认 nil
    var onRootChange: (@MainActor () -> Void)?

    nonisolated static let rootDefaultsKey = "wikiRootPath"

    nonisolated static var defaultRoot: URL {
        if let saved = UserDefaults.standard.string(forKey: rootDefaultsKey), !saved.isEmpty {
            return URL(fileURLWithPath: saved, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Curator", directoryHint: .isDirectory)
    }

    /// 待确认清单的落盘处；测试注入临时文件，应用用 shared
    private let proposalStore: PendingProposalStore

    init(root: URL = WikiLibrary.defaultRoot, proposalStore: PendingProposalStore = .shared) {
        self.root = root
        self.proposalStore = proposalStore
        fileStore = FileStore(root: root)
        try? fileStore.ensureLayout()
        // 不在 init 里同步扫描——761+ 条注入落在首帧 NSTableView 布局期会触发重入警告；
        // 首帧后由场景层（150ms）或 --curator-dump-stats 显式调用 refresh()。
    }

    // MARK: 读

    func refresh() {
        let loaded = proposalStore.load()
        if loaded != pendingProposals {
            pendingProposals = loaded
        }
        // stat-only 指纹：无文件变化整跳——否则每 2s 全量解析 761 个 md，点击被它堵住
        let fp = DirectoryFingerprint.capture(root: root)
        if fp == fingerprint, hasLoaded {
            return
        }
        fingerprint = fp
        let result = fileStore.scan()
        // 内容无变化不替换 items——避免每个轮询周期都触发 NSTableView 全量重载（重入警告/性能）
        if result.items != items {
            items = result.items
            version &+= 1
            graphRevision &+= 1
        }
        let pageResult = fileStore.scanPages()
        if pageResult.pages != pages {
            pages = pageResult.pages
            graphRevision &+= 1
        }
        failures = result.failures + pageResult.failures
        if let selectedPageSlug, page(slug: selectedPageSlug) == nil {
            self.selectedPageSlug = nil
        }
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
        selectedPageSlug = nil
        graphFocus = nil
        graphFocusHistory = []
        refresh()
        onRootChange?()
    }

    func item(id: String) -> WikiItem? {
        items.first { $0.id == id }
    }

    /// 远程只读面的图片字节入口（FR1.2/FR4.1）：只读库内路径（images/<id>.<ext>），
    /// 经 FileStore 安全化解析拒绝逃逸根目录；无本地图/读失败 = nil（端侧收 404）。
    /// 唯一新增的读方法——零写路径（261122-android-viewer 范围铁律）。
    func imageData(id: String) -> RemoteReadImageData? {
        guard let item = item(id: id), let ref = item.image, let url = fileStore.assetURL(forRelativeRef: ref), let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return RemoteReadImageData(
            data: data,
            contentType: RemoteReadImageData.contentType(forImageRef: ref)
        )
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
        let key = "\(scope)|\(query)"
        if filteredMemoVersion == version, filteredMemoKey == key {
            return filteredMemo
        }
        let computed = WikiQuery.filtered(items, scope: scope, query: query)
        filteredMemo = computed
        filteredMemoKey = key
        filteredMemoVersion = version
        return computed
    }

    private var filteredMemoVersion: UInt64?
    private var filteredMemoKey: String = ""
    private var filteredMemo: [WikiItem] = []

    /// 键盘 ↑↓ 导航：选中项在当前过滤结果内移动 offset 步（越界钳制）
    func moveSelection(by offset: Int) {
        let list = filtered
        guard !list.isEmpty else {
            selectedID = nil
            return
        }
        let current = selectedID.flatMap { id in list.firstIndex { $0.id == id } }
        let newIndex: Int = if let current {
            min(max(current + offset, 0), list.count - 1)
        } else {
            offset >= 0 ? 0 : list.count - 1
        }
        selectedID = list[newIndex].id
    }

    /// 换范围后让选中项跟上列表（2026-11-26 用户裁决）：点了别的目录，详情不再停在上一个目录的条目上
    /// （此前侧栏选「数据库」、中栏是它的条目、详情却显示别的目录里的那一条）。
    /// 原选中项还在新列表里就不动；不在就清空选中（详情出空选态）。
    /// 任何情况下都不替用户选（2026-12-01 用户裁决「永远不自动选, 什么情况下都不应该自动选」）：不选新列表第一条，启动时也不选。
    /// 只管换范围——搜索词每敲一个字列表都会变，跟着清太闪，不在此列。
    private func reconcileSelectionWithList() {
        let list = filtered
        if let selectedID, list.contains(where: { $0.id == selectedID }) {
            return
        }
        selectedID = nil
    }

    var tree: [WikiTree.Node] {
        if treeMemoVersion != version {
            treeMemo = WikiTree.build(from: items)
            treeMemoVersion = version
        }
        return treeMemo
    }

    private var treeMemoVersion: UInt64?
    private var treeMemo: [WikiTree.Node] = []

    var topTags: [(tag: String, count: Int)] {
        if topTagsMemoVersion != version {
            topTagsMemo = WikiQuery.topTags(items, limit: 12)
            topTagsMemoVersion = version
        }
        return topTagsMemo
    }

    private var topTagsMemoVersion: UInt64?
    private var topTagsMemo: [(tag: String, count: Int)] = []

    var allTagCounts: [(tag: String, count: Int)] {
        WikiQuery.tagCounts(items)
    }

    var inboxCount: Int {
        WikiQuery.inboxCount(items)
    }

    var starredCount: Int {
        WikiQuery.starredCount(items)
    }

    /// 「微信文章」目录里的条数：侧栏顶部「微信文章」那一行的计数（目录不在了就是 0）
    var weixinCount: Int {
        WikiQuery.weixinCount(items)
    }

    var totalCount: Int {
        items.count
    }

    // MARK: 写（全部经 FileStore 原子落盘，随后就地更新内存投影）

    /// 每个动到资料库文件的写路径，落盘成功后调一次
    private func noteWrite() {
        onWrite?()
    }

    /// 一个编号只能有一条：已经在库里就拒绝，不写第二个文件
    @discardableResult
    func create(_ draft: WikiItem, preferredDirectory dir: String? = "_inbox") throws -> WikiItem {
        if let existing = item(id: draft.id) {
            throw FileStoreError.duplicate(existing.path)
        }
        let saved = try fileStore.create(draft, preferredDirectory: dir)
        items.insert(saved, at: 0)
        version &+= 1
        noteWrite()
        graphRevision &+= 1
        return saved
    }

    @discardableResult
    func update(_ item: WikiItem) throws -> WikiItem {
        let saved = try fileStore.update(item)
        if let index = items.firstIndex(where: { $0.id == saved.id }) {
            items[index] = saved
            version &+= 1
            graphRevision &+= 1
        }
        noteWrite()
        return saved
    }

    @discardableResult
    func toggleStar(id: String) throws -> WikiItem? {
        guard var item = item(id: id) else { return nil }
        item.starred.toggle()
        return try update(item)
    }

    /// 归位（agent/MCP 同径）：建目录+移动；就地换掉内存里的条目（新 path），
    /// 不再全量重扫——id / created 不变，排序与选中都不受影响。
    @discardableResult
    func move(id: String, toDirectory dir: String) throws -> WikiItem {
        guard let item = item(id: id) else { throw FileStoreError.notFound(id) }
        let moved = try fileStore.move(item, toDirectory: dir)
        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index] = moved
        }
        version &+= 1
        noteWrite()
        graphRevision &+= 1
        return moved
    }

    /// agent 提交建议归位（MCP propose_move）：落盘到待确认清单并同步内存，侧栏「待确认」即刻出现
    func proposeMove(id: String, destDir: String, reason: String) throws {
        try proposalStore.add(id: id, destDir: destDir, reason: reason)
        pendingProposals = proposalStore.load()
    }

    /// 删除 = 移入废纸篓；选择自动收起。
    func delete(id: String) throws {
        guard let target = item(id: id) else { throw FileStoreError.notFound(id) }
        try fileStore.delete(target)
        if selectedID == id {
            selectedID = nil
        }
        items.removeAll { $0.id == id }
        if graphFocus == .item(id) {
            graphFocus = nil
        }
        version &+= 1
        noteWrite()
        graphRevision &+= 1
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

    // MARK: 来源列表（_sources/：来源目录「同步」保存的列表，不是条目）

    func sourceList(named fileName: String) -> Data? {
        fileStore.readSourceList(named: fileName)
    }

    /// 算一次资料库写入：GitHub 同步随后把它推上去
    func saveSourceList(_ data: Data, named fileName: String) throws {
        try fileStore.writeSourceList(data, named: fileName)
        noteWrite()
    }

    // MARK: Wiki 页（agent 直接写，每次写记一行日志；不移动、不删除任何条目）

    func page(slug: String) -> WikiPage? {
        pages.first { $0.slug == slug }
    }

    /// 引用了这一条的 Wiki 页（条目详情里的反向链接）
    func pagesReferencing(itemID: String) -> [WikiPage] {
        pages.filter { $0.itemRefs.contains(itemID) }
    }

    struct PageWriteResult: Equatable {
        let page: WikiPage
        /// true = 新建；false = 覆盖了同名的那一页
        let created: Bool
    }

    /// 写一页：页名缺省按标题推导；同名即覆盖（就是更新）。写后就地更新内存，并在 log.md 记一行
    @discardableResult
    func writePage(slug requested: String?, title: String, summary: String, body: String, now: Date = .now) throws -> PageWriteResult {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw WikiPageError.missingTitle }
        let slug: String
        if let requested = requested?.trimmingCharacters(in: .whitespacesAndNewlines), !requested.isEmpty {
            guard WikiPageCodec.isValidSlug(requested) else { throw WikiPageError.invalidSlug(requested) }
            slug = requested
        } else {
            slug = WikiPageCodec.slug(for: title)
        }
        let created = page(slug: slug) == nil
        let page = WikiPage(
            slug: slug,
            title: title,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            updated: now,
            body: body.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        try fileStore.writePage(page)
        pages.removeAll { $0.slug == slug }
        pages.insert(page, at: 0)
        graphRevision &+= 1
        try fileStore.appendWikiLog(WikiPageCodec.logLine(action: created ? "新建" : "更新", page: page, at: now))
        noteWrite()
        return PageWriteResult(page: page, created: created)
    }

    /// 删一页：移入废纸篓，记一行日志
    func deletePage(slug: String, now: Date = .now) throws {
        guard let page = page(slug: slug) else { throw WikiPageError.notFound(slug) }
        try fileStore.deletePage(slug: slug)
        pages.removeAll { $0.slug == slug }
        if selectedPageSlug == slug {
            selectedPageSlug = nil
        }
        if graphFocus == .wiki(slug) {
            graphFocus = nil
        }
        graphRevision &+= 1
        try fileStore.appendWikiLog(WikiPageCodec.logLine(action: "删除", page: page, at: now))
        noteWrite()
    }

    /// _wiki/log.md 全文（没有 = nil）
    var wikiLog: String? {
        fileStore.readWikiLog()
    }

    /// 从条目详情跳到一页 Wiki
    func openPage(slug: String) {
        selectedPageSlug = slug
        scope = .wiki
    }

    /// 从 Wiki 页里点条目：回到「全部」并选中那一条（被搜索词挡住时先清搜索）
    func revealItem(id: String) {
        guard item(id: id) != nil else { return }
        query = ""
        scope = .all
        selectedID = id
    }

    /// 跳进知识图谱的「关联探索」并以目标条目或 Wiki 页为中心展开
    func openInGraph(_ focus: WikiGraphFocus) {
        if let current = graphFocus, current != focus {
            graphFocusHistory.append(current)
            if graphFocusHistory.count > 20 {
                graphFocusHistory.removeFirst()
            }
        }
        graphFocus = focus
        graphTab = .explore
        scope = .graph
    }

    /// 图谱 Tab 2 顺藤摸瓜时退回上一个中心
    func stepBackGraphFocus() {
        guard let previous = graphFocusHistory.popLast() else { return }
        graphFocus = previous
        graphTab = .explore
    }

    /// 采纳一条建议：真 move + 从待确认移除
    func adoptProposal(_ proposal: Proposal) throws -> WikiItem {
        try adoptProposal(proposal, toDirectory: proposal.destDir)
    }

    /// 改目录（requirements §4.3「e 改目录」）：建议放得不对、又不想否决——直接放进你选的目录，
    /// 并从待确认移除。与采纳同一条路径，只是目的地换成你选的
    func adoptProposal(_ proposal: Proposal, toDirectory dir: String) throws -> WikiItem {
        let moved = try move(id: proposal.id, toDirectory: dir)
        try? proposalStore.remove(id: proposal.id)
        pendingProposals.removeAll { $0.id == proposal.id }
        return moved
    }

    /// 否决一条建议：只从待确认移除，不动文件
    func rejectProposal(_ proposal: Proposal) {
        try? proposalStore.remove(id: proposal.id)
        pendingProposals.removeAll { $0.id == proposal.id }
    }

    /// 采纳全部建议；返回 (成功数, 失败数)
    func adoptAllProposals() -> (applied: Int, failed: Int) {
        var ok = 0, bad = 0
        for proposal in pendingProposals {
            do {
                _ = try adoptProposal(proposal)
                ok += 1
            } catch {
                bad += 1
            }
        }
        return (ok, bad)
    }

    /// 状态四段（详情分段设置；nil = 清除）
    func setStatus(id: String, status: ItemStatus?) throws -> WikiItem {
        guard var item = item(id: id) else { throw FileStoreError.notFound(id) }
        item.status = status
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
