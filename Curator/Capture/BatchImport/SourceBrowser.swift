import Foundation
import Observation

// MARK: - 来源浏览器（侧栏「B 站」「Dia」两个目录背后的状态：保存的列表 / 多选 / 收藏）

//
// 2026-11-28 用户：侧栏两个来源目录里逐条看（网格）、点开详情，右上角「选择」进多选，底部胶囊「全选 / 收藏 / 取消」。
// 收进来的进「待整理」，之后由 agent 经 MCP 归类。
// 2026-11-29 用户纠正（原话）：「我点同步, 是把列表同步成最新的, 不是进收藏, 同步和现在的刷新是同一个功能. 应该删除一个.
// 同步以后, 把最新列表落库, 不是进收藏, 这样我在手机上也能看, 我落库的意义在于我在手机上也能看, 有列表就够了!」
// 「收藏需要我自己一个一个点击! 不然我要选择干嘛啊!」
// - 「同步」= 原来的「刷新」+ 把拉到的清单与条目存成一份快照（SourceSnapshot，落资料库的 `_sources/`，随资料库同步到 GitHub）。它不收任何东西；
// - 进来源目录读的是上次同步保存的快照，不联网；点「同步」才联网重拉、覆盖快照；
// - 收藏永远是用户自己点（详情里的「收藏」，或多选后「收藏」）；
// - 清单（tab 条上的一项）：Dia = 各顶层收藏夹 + 书签栏 + 打开的网址；B 站 = 各收藏夹 + 稍后再看；
// - 「打开的网址」= 同步那一刻开着、但不在书签里的网址（同一个网址开着多个算一次，本地文件等不成条目的不算）。
// 2026-12-02 用户：「加一个需求, github 星标, 我 github 上有很多我 star 的项目, 也要列出来」——
// 第三个来源目录 GitHub：清单只有「星标」一页（全部星标，最近星标的在前），同步 / 收藏 / 多选口径与上面相同。
// 登录态不自己管：令牌每次同步现问本机的 gh（GitHubStarsCLI），没有可用的登录就报成这个目录的同步失败。

@Observable
@MainActor
final class SourceBrowser {
    enum BilibiliState: Equatable {
        /// 还没同步过（没有保存的列表）
        case neverSynced
        case loggedIn
        case loggedOut
        /// 上一次同步没做成，带原因
        case failed(String)
    }

    /// 一次同步做成的样子（界面据此出提示）
    enum SyncOutcome: Equatable {
        case synced
        /// 做成了，但读不到 Dia 开着的标签页，「打开的网址」这次是空的
        case syncedOpenTabsUnavailable
    }

    /// 收一批条目的结果（提示条 / 弹窗上写真实数字）
    struct CollectReport: Equatable {
        var created = 0
        /// 收之前就已经在库里的
        var existing = 0
        /// 中途停掉、没来得及收的
        var stopped = 0
        var failed = 0
        var failures: [String] = []
    }

    let library: WikiLibrary
    let capture: WikiCaptureService
    /// 保存的列表落在这里
    let store: SourceSnapshotStore
    /// B 站登录会话（扫码登录 + 接口传输）
    let bilibiliSession: BilibiliSession
    let bilibili: BilibiliClient
    /// GitHub 星标（GraphQL 分页；令牌问本机 gh）
    let github: GitHubStarsClient
    private let readDiaTabs: () async throws -> [DiaTab]
    private let loadBookmarks: () -> DiaBookmarkLibrary
    let runner = BatchRunner()

    /// 保存的列表
    /// 每个目录保存下来的列表（进目录时从盘上读进来；同步成功后替换）。没有 = 没同步过
    private(set) var snapshots: [SourceSection: SourceSnapshot] = [:]
    /// 哪些目录已经从盘上读过（读过而没有 = 确实没同步过）
    private(set) var loadedSections: Set<SourceSection> = []
    private(set) var bilibiliState: BilibiliState = .neverSynced

    /// 同步
    /// 正在同步哪个目录；nil = 没在同步
    private(set) var syncingSection: SourceSection?
    /// 每个目录上一次同步没做成的原因（nil = 那个目录上一次做成了，或还没同步过）。
    /// 按目录分开记：两个来源的失败互不相干，一个成功也不该抹掉另一个的失败
    private(set) var syncFailures: [SourceSection: String] = [:]
    /// 每个目录上一次同步做成的样子；没做成时不变
    private(set) var lastSyncOutcomes: [SourceSection: SyncOutcome] = [:]
    /// 每同步完一次 +1：视图据此出提示
    private(set) var syncToken = 0

    /// 浏览
    /// 每个目录此刻停在哪个清单（tab 条的选中项）
    private(set) var activeShelfIDs: [SourceSection: String] = [:]
    /// 来源目录里的搜索词（工具栏搜索框；⌘F 聚焦）：只筛当前清单在网格里显示的条目，
    /// 不动保存的列表、不影响「已在库」。各来源共用一个词，与库里的搜索跨范围保留同口径
    var query = ""
    private var selecting = false
    /// 是否处于多选。收藏进行中退不出：进度与「停止」只在多选条里，退出了后台还在收、却停不了；
    /// 收完（停下来收尾也算）自动退出
    var isSelecting: Bool {
        get { selecting }
        set {
            let next = isCollecting || newValue
            guard next != selecting else { return }
            selecting = next
            if next {
                // 进多选时收起详情：详情是浮在网格上的浮层，多选时网格要整幅可用
                selectedItem = nil
            } else {
                selectedItemIDs = []
            }
        }
    }

    /// 多选勾中的条目（只属于当前清单）
    var selectedItemIDs: Set<String> = []
    /// 详情栏显示的那一条（经 select 设置，换清单即清空）；nil = 没选
    private(set) var selectedItem: SourceItem?
    /// 登录页是否打开（界面据此出 sheet）
    var showsBilibiliLogin = false
    private(set) var isCollecting = false
    /// 最近一批收藏的结果
    private(set) var lastReport: CollectReport?
    /// 每收完一批 +1：视图据此出提示
    private(set) var reportToken = 0

    /// 同步与收藏共用一条队列：任一在跑，其它的发起都挡住
    var isBusy: Bool {
        runner.isRunning || syncingSection != nil
    }

    /// 条目是否已在库（按判重 key 记）；库变了就作废（invalidateLibraryMemo）
    @ObservationIgnored private var existingMemo: [String: Bool] = [:]

    init(
        library: WikiLibrary,
        capture: WikiCaptureService,
        bilibiliTransport: (any BilibiliTransport)? = nil,
        bilibiliSession: BilibiliSession = BilibiliSession(),
        github: GitHubStarsClient? = nil,
        readDiaTabs: @escaping () async throws -> [DiaTab] = { try await DiaTabReader.readTabs() },
        loadBookmarks: @escaping () -> DiaBookmarkLibrary = { DiaBookmarks.load() }
    ) {
        self.library = library
        self.capture = capture
        store = SourceSnapshotStore(library: library)
        self.bilibiliSession = bilibiliSession
        bilibili = BilibiliClient(transport: bilibiliTransport ?? bilibiliSession)
        self.github = github ?? GitHubStarsClient(transport: GitHubSession(), tokenProvider: GitHubStarsCLI.authToken)
        self.readDiaTabs = readDiaTabs
        self.loadBookmarks = loadBookmarks
    }

    // MARK: 清单与条目

    /// 这个目录有没有保存下来的列表
    func hasSnapshot(_ section: SourceSection) -> Bool {
        snapshots[section] != nil
    }

    /// 目录下的清单（tab 条自左而右）= 保存的那份。B 站登录过期时不出清单（界面换成登录入口）
    func shelves(in section: SourceSection) -> [SourceShelf] {
        if section == .bilibili, bilibiliState == .loggedOut {
            return []
        }
        return snapshots[section]?.shelves.map(\.shelf) ?? []
    }

    /// 没有清单可列时，tab 条位置上的一行字（整栏说明在内容区）。各来源说各的：
    /// Dia 不要登录，没有清单只可能是还没同步过——不能拿 B 站的登录态去说 Dia；
    /// GitHub 同理（它的登录问题记在自己的同步失败里）
    func statusLine(in section: SourceSection) -> String {
        switch section {
        case .bilibili:
            bilibiliStatusLine
        case .dia:
            hasSnapshot(.dia) ? "" : "还没有同步过"
        case .github:
            hasSnapshot(.github) ? "" : (syncFailures[.github] == nil ? "还没有同步过" : "GitHub 读不出来")
        }
    }

    /// B 站没有清单可列时的那行字，按登录态
    private var bilibiliStatusLine: String {
        switch bilibiliState {
        case .neverSynced: "还没有同步过"
        case .loggedOut: "还没有登录 B 站"
        case .failed: "B 站读不出来"
        case .loggedIn: ""
        }
    }

    /// 目录此刻停着的清单；没选过 = 第一个
    func activeShelf(in section: SourceSection) -> SourceShelf? {
        let list = shelves(in: section)
        if let id = activeShelfIDs[section], let shelf = list.first(where: { $0.id == id }) {
            return shelf
        }
        return list.first
    }

    func selectShelf(_ shelf: SourceShelf) {
        activeShelfIDs[shelf.section] = shelf.id
        isSelecting = false
        selectedItem = nil
    }

    /// 详情栏显示这一条；nil = 收起详情
    func select(_ item: SourceItem?) {
        selectedItem = item
    }

    /// 一页清单的条目
    func items(in shelf: SourceShelf?) -> [SourceItem] {
        guard let shelf else { return [] }
        return snapshots[shelf.section]?.items(inShelf: shelf.id) ?? []
    }

    /// 一页清单的条目，按搜索词筛过——网格、「选择」与底部胶囊用的是这一份
    func visibleItems(in shelf: SourceShelf?) -> [SourceItem] {
        SourceSearch.filter(items(in: shelf), query: query)
    }

    /// 有几份 Dia 书签文件读不出来（页内说明行用）
    func unreadableBookmarkFiles(in section: SourceSection) -> [String] {
        section == .dia ? snapshots[section]?.unreadableBookmarkFiles ?? [] : []
    }

    /// 手机端经远程读面读的就是这一份：内存里没有就先从盘上读（与进目录读的是同一份）
    func savedSnapshot(for section: SourceSection) -> SourceSnapshot? {
        load(section: section)
        return snapshots[section]
    }

    // MARK: 进目录 / 同步

    /// 进目录：把保存的列表读进来，不联网。每个目录只读一次盘
    func load(section: SourceSection) {
        guard !loadedSections.contains(section) else { return }
        loadedSections.insert(section)
        let snapshot = store.load(section)
        snapshots[section] = snapshot
        if section == .bilibili {
            bilibiliState = snapshot == nil ? .neverSynced : .loggedIn
        }
    }

    /// 盘上的列表在别处变了（GitHub 同步取回了另一台 Mac 存的、换了资料库目录）：读过的目录重读一遍。
    /// 正在同步的那个不动——它马上会写上更新的一份
    func reloadSavedLists() {
        for section in loadedSections where section != syncingSection {
            let saved = store.load(section)
            guard saved != snapshots[section] else { continue }
            snapshots[section] = saved
            if section == .bilibili {
                bilibiliState = saved == nil ? .neverSynced : .loggedIn
            }
            // 新列表里没有了的，不能还勾着、还开着详情
            let remaining = Set(snapshots.values.flatMap(\.itemIDs))
            selectedItemIDs.formIntersection(remaining)
            if let selectedItem, !remaining.contains(selectedItem.id) {
                self.selectedItem = nil
            }
        }
    }

    /// 同步这个目录（就是原来的「刷新」）：把清单与条目拉成最新的，存成快照覆盖旧的。
    /// 只保存列表，不收任何东西。做不成时旧快照原样留着。
    func sync(section: SourceSection) async {
        guard syncingSection == nil, !runner.isRunning else { return }
        syncingSection = section
        defer { syncingSection = nil }
        loadedSections.insert(section)
        do {
            let fetched = try await fetchSnapshot(section)
            try store.save(fetched.snapshot, for: section)
            snapshots[section] = fetched.snapshot
            if section == .bilibili {
                bilibiliState = .loggedIn
            }
            syncFailures[section] = nil
            lastSyncOutcomes[section] = fetched.outcome
        } catch {
            syncFailures[section] = SourceMessage.describe(error)
            if section == .bilibili {
                bilibiliState = SourceMessage.bilibiliState(after: error)
            }
        }
        // 清单可能变了：回到第一个清单，清掉多选与详情
        activeShelfIDs[section] = nil
        isSelecting = false
        selectedItem = nil
        syncToken &+= 1
    }

    /// 那个目录上一次同步没做成的原因；nil = 上一次做成了，或还没同步过
    func syncFailure(in section: SourceSection) -> String? {
        syncFailures[section]
    }

    /// 给手机的同步状态：与 Mac 上这个目录此刻说的一致——B 站登录过期就是登录入口（不列清单），
    /// 上次同步没做成就带上原因（2026-12-01 用户：「Mac 显示什么, mobile 显示什么」）
    func remoteSyncState(for section: SourceSection) -> RemoteReadModels.SourceSyncState {
        load(section: section)
        return RemoteReadModels.SourceSyncState(
            loginRequired: section == .bilibili && bilibiliState == .loggedOut,
            syncFailure: syncFailures[section]
        )
    }

    /// 那个目录上一次同步做成的样子；没做成时不变
    func lastSyncOutcome(in section: SourceSection) -> SyncOutcome? {
        lastSyncOutcomes[section]
    }

    /// 登录页关掉后：登录成功了就立刻同步一次 B 站
    func recheckBilibiliLogin() async -> Bool {
        await sync(section: .bilibili)
        return syncFailures[.bilibili] == nil
    }

    private func fetchSnapshot(_ section: SourceSection) async throws -> (snapshot: SourceSnapshot, outcome: SyncOutcome) {
        switch section {
        case .bilibili:
            return try await (fetchBilibiliSnapshot(), .synced)
        case .dia:
            var tabs: [DiaTab] = []
            var tabsUnavailable = false
            do {
                tabs = try await readDiaTabs()
            } catch {
                // Dia 没在运行 / 没授权：书签照样同步，「打开的网址」这次是空的，结果里说明
                tabsUnavailable = true
            }
            let snapshot = Self.diaSnapshot(bookmarks: loadBookmarks(), tabs: tabs)
            return (snapshot, tabsUnavailable ? .syncedOpenTabsUnavailable : .synced)
        case .github:
            return try await (fetchGitHubSnapshot(), .synced)
        }
    }

    /// GitHub：全部星标成一页清单，最近星标的在前；一个都没星标就不成清单（整栏说明说「还没有星标」）。
    /// 没有可用的登录时抛出，旧快照原样留着
    private func fetchGitHubSnapshot() async throws -> SourceSnapshot {
        let repos = try await github.starredRepositories()
        guard !repos.isEmpty else { return SourceSnapshot(syncedAt: .now, shelves: []) }
        return SourceSnapshot(shelves: [SourceSnapshot.Shelf(
            shelf: SourceShelf(kind: .githubStars, count: repos.count),
            items: repos.map { SourceItem(starred: $0) }
        )])
    }

    /// B 站：各收藏夹（翻页拉完）+ 稍后再看。没登录 / 风控时抛出
    private func fetchBilibiliSnapshot() async throws -> SourceSnapshot {
        let folders = try await bilibili.favoriteFolders()
        var shelves: [SourceSnapshot.Shelf] = []
        for folder in folders {
            let videos = try await bilibili.favoriteVideos(folderID: folder.id)
            let tag = ImportSourceTag.bilibiliFolder(folder.displayName)
            shelves.append(SourceSnapshot.Shelf(
                shelf: SourceShelf(kind: .bilibiliFolder(id: folder.id), title: folder.displayName, count: videos.count),
                items: videos.map { SourceItem(bilibili: $0, tag: tag) }
            ))
        }
        let watchLater = try await bilibili.watchLater()
        shelves.append(SourceSnapshot.Shelf(
            shelf: SourceShelf(kind: .bilibiliWatchLater, count: watchLater.count),
            items: watchLater.map { SourceItem(bilibili: $0, tag: ImportSourceTag.watchLater) }
        ))
        return SourceSnapshot(shelves: shelves)
    }

    /// Dia 的列表：各顶层收藏夹（夹里的书签含子文件夹的）→ 书签栏直属的 → 打开的网址里不在书签的。
    /// 空文件夹不成清单；同一个网址开着多个只算一次；本地文件等不成条目的不算
    static func diaSnapshot(bookmarks: DiaBookmarkLibrary, tabs: [DiaTab], syncedAt: Date = .now) -> SourceSnapshot {
        var shelves: [SourceSnapshot.Shelf] = []
        var bookmarked: [SourceItem] = []
        for root in bookmarks.roots {
            if root.isFolder {
                let items = root.allBookmarks.map(SourceItem.init(bookmark:))
                guard !items.isEmpty else { continue }
                let shelf = SourceShelf(kind: .diaBookmarks(folderID: root.id), title: root.title, count: items.count)
                shelves.append(SourceSnapshot.Shelf(shelf: shelf, items: items))
                bookmarked += items
            } else {
                bookmarked.append(SourceItem(bookmark: root))
            }
        }
        let loose = bookmarks.roots.filter { !$0.isFolder }.map(SourceItem.init(bookmark:))
        if !loose.isEmpty {
            shelves.append(SourceSnapshot.Shelf(
                shelf: SourceShelf(kind: .diaLooseBookmarks, count: loose.count),
                items: loose
            ))
        }
        // 与书签是同一个网址的标签页：它属于收藏夹的那一页，不在这里重复（判重用资料库同一把尺子）
        let bookmarkKeys = Set(bookmarked.map { ImportCandidateRules.libraryKey(for: $0.url) })
        var seen = Set<String>()
        var open: [DiaTab] = []
        for tab in tabs where ImportCandidateRules.isSupported(tab.url) {
            let key = ImportCandidateRules.libraryKey(for: tab.url)
            if bookmarkKeys.contains(key) {
                continue
            }
            if seen.insert(key).inserted {
                open.append(tab)
            }
        }
        shelves.append(SourceSnapshot.Shelf(
            shelf: SourceShelf(kind: .diaOpenTabs, count: open.count),
            items: open.map(SourceItem.init(tab:))
        ))
        return SourceSnapshot(syncedAt: syncedAt, shelves: shelves, unreadableBookmarkFiles: bookmarks.unreadable)
    }

    // MARK: 已在库

    func isInLibrary(_ item: SourceItem) -> Bool {
        let key = ImportCandidateRules.libraryKey(for: item.url)
        if let cached = existingMemo[key] {
            return cached
        }
        let found = library.find(canonicalKey: key) != nil
        existingMemo[key] = found
        return found
    }

    func libraryItem(for item: SourceItem) -> WikiItem? {
        library.find(canonicalKey: ImportCandidateRules.libraryKey(for: item.url))
    }

    /// 已在库：回到「全部」并选中那一条（被搜索词挡住时先清搜索，与拖拽收录撞库时同一个做法）
    func revealInLibrary(_ item: SourceItem) {
        guard let libraryItem = libraryItem(for: item) else { return }
        select(nil)
        isSelecting = false
        library.scope = .all
        if !library.filtered.contains(where: { $0.id == libraryItem.id }) {
            library.query = ""
        }
        library.selectedID = libraryItem.id
    }

    func invalidateLibraryMemo() {
        existingMemo.removeAll()
    }
}

// MARK: - 多选与收藏

extension SourceBrowser {
    func togglePicked(_ item: SourceItem) {
        if selectedItemIDs.contains(item.id) {
            selectedItemIDs.remove(item.id)
        } else {
            selectedItemIDs.insert(item.id)
        }
    }

    /// 全选；已经全选了再点一次 = 全部取消
    func pickAll(in items: [SourceItem]) {
        selectedItemIDs = areAllPicked(in: items) ? [] : Set(items.map(\.id))
    }

    /// 勾中的是否已经盖住这一页的全部条目（选择集里可能还留着别的页的旧 id，所以不能直接比个数）
    func areAllPicked(in items: [SourceItem]) -> Bool {
        !items.isEmpty && items.allSatisfy { selectedItemIDs.contains($0.id) }
    }

    func pickedItems(in items: [SourceItem]) -> [SourceItem] {
        items.filter { selectedItemIDs.contains($0.id) }
    }

    /// 收一批条目进「待整理」：已在库的、不支持的（本地文件等）跳过，同一条链接只收一次。
    /// 这是用户亲手点的收藏——同步从不走这里。同步发起，收尾时结果写 lastReport、reportToken +1，界面据此出提示。
    func collect(_ items: [SourceItem]) {
        guard !runner.isRunning, syncingSection == nil else { return }
        var report = CollectReport()
        var jobs: [BatchJob] = []
        var seen = Set<String>()
        for item in items where ImportCandidateRules.isSupported(item.url) {
            let key = ImportCandidateRules.libraryKey(for: item.url)
            guard seen.insert(key).inserted else { continue }
            if library.find(canonicalKey: key) != nil {
                report.existing += 1
                continue
            }
            jobs.append(.capture(item.candidate))
        }
        guard !jobs.isEmpty else {
            finishCollect(report)
            return
        }
        isCollecting = true
        runner.run(jobs) { job in
            await self.captureJob(job)
        } completion: { progress in
            report.created = progress.succeeded
            // 停下来时还没轮到的不在队列的进度里（total − done），它们同样是没来得及收
            report.stopped = progress.skipped + (progress.total - progress.done)
            report.failed = progress.failed
            report.failures = progress.failures
            self.finishCollect(report)
        }
    }

    func stopCollecting() {
        runner.cancel()
    }

    private func finishCollect(_ report: CollectReport) {
        isCollecting = false
        isSelecting = false
        existingMemo.removeAll()
        lastReport = report
        reportToken &+= 1
    }

    private func captureJob(_ job: BatchJob) async -> BatchResult {
        guard case let .capture(candidate) = job else { return .skipped }
        do {
            let outcome = try await capture.submit(ImportCandidateRules.payload(for: candidate))
            switch outcome {
            case .created: return .succeeded
            case .existing: return .skipped
            }
        } catch is CancellationError {
            return .skipped
        } catch let error as URLError where error.code == .cancelled {
            // 中途按「停止」：在途请求被取消，算没来得及收，不算失败
            return .skipped
        } catch {
            // 走到这里 = 这一条被拒收（404 / 410 的失效链接，或落盘出错）。抓不到元数据不算：
            // 收录管线会降级落库（标题、封面用来源给的），所以断网 / 风控不会漏条目
            return .failed("\(candidate.title)：\(error.localizedDescription)")
        }
    }
}
