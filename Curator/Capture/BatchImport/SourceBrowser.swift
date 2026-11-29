import Foundation
import Observation

// MARK: - 来源浏览器（侧栏「B 站」「Dia」两个目录背后的状态：清单 / 条目 / 多选 / 收藏）

//
// 2026-11-28 用户改主意：不再「勾来源 → 整夹同步」，而是在侧栏的两个来源目录里逐条看（网格）、点开详情，
// 右上角「选择」进多选，底部胶囊「全选 / 收藏 / 取消」。收进来的仍进「待整理」，之后由 agent 经 MCP 归类。
// - 清单（tab 条上的一项）：Dia = 各顶层收藏夹 + 打开的网址；B 站 = 各收藏夹 + 稍后再看；
// - 条目按需拉：Dia 的书签直接读文件（进目录即有），B 站的清单点到哪个才拉哪个（默认夹 791 条要翻 40 页）；
// - 「打开的网址」沿用 2026-11-28 的口径 = 开着、但不在书签里的网址（Dia 把迁进来的收藏又各开成了一个标签页：
//   975 个标签页里 764 个就是收藏里的页），同一个网址开了多个算一次，本地文件等不成条目的不算。

@Observable
@MainActor
final class SourceBrowser {
    /// 一页清单的条目状态
    enum ShelfLoad: Equatable {
        case idle
        case loading
        case loaded([SourceItem])
        case failed(String)

        var items: [SourceItem]? {
            if case let .loaded(items) = self {
                items
            } else {
                nil
            }
        }
    }

    enum DiaState: Equatable {
        case idle, loading, loaded
        case unavailable(String)
    }

    enum BilibiliState: Equatable {
        case idle, loading, loggedOut
        /// 已登录，带用户名
        case loggedIn(String)
        case failed(String)
    }

    /// 「打开的网址」的几个数（统计口径，页面上的说明行 2026-11-29 已按用户要求删掉）：Dia 一共开着几个标签页、
    /// 其中几个与书签重复、真正列出来几个
    struct OpenTabCounts: Equatable {
        var open = 0
        var inBookmarks = 0
        var collected = 0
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

    /// 进了一个目录多久之内再回来不重读
    static let reloadInterval: TimeInterval = 30

    let library: WikiLibrary
    let capture: WikiCaptureService
    /// B 站登录会话（扫码登录 + 接口传输）
    let bilibiliSession: BilibiliSession
    let bilibili: BilibiliClient
    private let readDiaTabs: () async throws -> [DiaTab]
    private let loadBookmarks: () -> DiaBookmarkLibrary
    let runner = BatchRunner()

    /// Dia
    /// 顶层收藏夹各一个清单（读 Dia 书签时排好）
    private(set) var bookmarkShelves: [SourceShelf] = []
    /// 各收藏夹的书签（清单 id → 条目）与书签栏直属的书签，读 Dia 书签时一次投影好
    private(set) var shelfBookmarkItems: [String: [SourceItem]] = [:]
    private(set) var looseItems: [SourceItem] = []
    private(set) var unreadableBookmarks: [String] = []
    private(set) var hasLoadedBookmarks = false
    private(set) var diaState: DiaState = .idle
    /// 「打开的网址」真正列出来的条目（见 refreshOpenTabs）
    private(set) var openTabs: [DiaTab] = []
    private(set) var openTabCounts = OpenTabCounts()

    // B 站
    private(set) var bilibiliState: BilibiliState = .idle
    private(set) var bilibiliFolders: [BilibiliFolder] = []
    /// 稍后再看的条数；nil = 还没拉
    private(set) var watchLaterCount: Int?
    /// B 站各清单已拉的条目（清单 id → 状态）；Dia 的清单直接从书签 / 标签页投影，不缓存
    private(set) var shelfLoads: [String: ShelfLoad] = [:]

    // 浏览
    /// 每个目录此刻停在哪个清单（tab 条的选中项）
    private(set) var activeShelfIDs: [SourceSection: String] = [:]
    var isSelecting = false {
        didSet {
            if !isSelecting, oldValue {
                selectedItemIDs = []
            }
            // 进多选时收起详情：详情是浮在网格上的浮层，多选时网格要整幅可用
            if isSelecting, !oldValue {
                selectedItem = nil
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

    @ObservationIgnored private var diaTabs: [DiaTab] = []
    /// 条目是否已在库（按判重 key 记）；库变了就作废（invalidateLibraryMemo）
    @ObservationIgnored private var existingMemo: [String: Bool] = [:]
    @ObservationIgnored private var isReadingTabs = false
    @ObservationIgnored private var loadedAt: [SourceSection: Date] = [:]

    init(
        library: WikiLibrary,
        capture: WikiCaptureService,
        bilibiliTransport: (any BilibiliTransport)? = nil,
        bilibiliSession: BilibiliSession = BilibiliSession(),
        readDiaTabs: @escaping () async throws -> [DiaTab] = { try await DiaTabReader.readTabs() },
        loadBookmarks: @escaping () -> DiaBookmarkLibrary = { DiaBookmarks.load() }
    ) {
        self.library = library
        self.capture = capture
        self.bilibiliSession = bilibiliSession
        bilibili = BilibiliClient(transport: bilibiliTransport ?? bilibiliSession)
        self.readDiaTabs = readDiaTabs
        self.loadBookmarks = loadBookmarks
    }

    // MARK: 清单与条目

    /// 目录下的清单（tab 条自左而右）：Dia = 各顶层收藏夹（+ 书签栏直属的书签）+ 打开的网址；B 站 = 各收藏夹 + 稍后再看
    func shelves(in section: SourceSection) -> [SourceShelf] {
        switch section {
        case .dia:
            var result = bookmarkShelves
            if !looseItems.isEmpty {
                result.append(SourceShelf(kind: .diaLooseBookmarks, count: looseItems.count))
            }
            result.append(SourceShelf(kind: .diaOpenTabs, count: diaState == .loaded ? openTabs.count : nil))
            return result
        case .bilibili:
            guard case .loggedIn = bilibiliState else { return [] }
            var result = bilibiliFolders.map {
                SourceShelf(kind: .bilibiliFolder(id: $0.id), title: $0.displayName, count: $0.mediaCount)
            }
            result.append(SourceShelf(kind: .bilibiliWatchLater, count: watchLaterCount))
            return result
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

    /// 一页清单此刻的条目状态。Dia 的清单直接投影（书签即时、标签页等 Dia 读完）；B 站的读缓存（没拉过 = idle）
    func load(of shelf: SourceShelf) -> ShelfLoad {
        switch shelf.kind {
        case let .diaBookmarks(folderID):
            guard hasLoadedBookmarks else { return .failed("读不到 Dia 的书签") }
            let id = SourceShelf(kind: .diaBookmarks(folderID: folderID)).id
            return .loaded(shelfBookmarkItems[id] ?? [])
        case .diaLooseBookmarks:
            guard hasLoadedBookmarks else { return .failed("读不到 Dia 的书签") }
            return .loaded(looseItems)
        case .diaOpenTabs:
            switch diaState {
            case .idle, .loading:
                return .loading
            case .loaded:
                return .loaded(openTabs.map(SourceItem.init(tab:)))
            case let .unavailable(message):
                return .failed(message)
            }
        case .bilibiliFolder, .bilibiliWatchLater:
            return shelfLoads[shelf.id] ?? .idle
        }
    }

    func items(in shelf: SourceShelf?) -> [SourceItem] {
        shelf.map { load(of: $0).items ?? [] } ?? []
    }

    // MARK: 加载

    /// 进目录 / 回到目录时调用：Dia 读书签并读标签页，B 站查登录态并拉收藏夹清单。
    /// 刚读过（reloadInterval 内）不重复读；要重来走 refresh。
    func load(section: SourceSection, force: Bool = false) async {
        if !force, Date().timeIntervalSince(loadedAt[section] ?? .distantPast) < Self.reloadInterval {
            return
        }
        loadedAt[section] = .now
        switch section {
        case .dia: await loadDia()
        case .bilibili: await loadBilibili()
        }
    }

    /// 刷新：清单重来，B 站已拉的条目丢掉，当前页重新拉
    func refresh(section: SourceSection) async {
        if section == .bilibili {
            shelfLoads.removeAll()
            watchLaterCount = nil
        }
        invalidateLibraryMemo()
        await load(section: section, force: true)
        if let shelf = activeShelf(in: section) {
            loadItemsIfNeeded(shelf)
        }
    }

    /// B 站的清单：没拉过就拉（点到哪个 tab 拉哪个）。拉取不随页面离开而中断——拉完进缓存，回来直接有
    func loadItemsIfNeeded(_ shelf: SourceShelf) {
        guard shelf.section == .bilibili, shelfLoads[shelf.id] == nil else { return }
        shelfLoads[shelf.id] = .loading
        Task { await fetch(shelf) }
    }

    /// 某一页读失败了：整个目录的状态坏了（B 站掉登录 / 风控，Dia 没开）就重来整个目录，否则只重拉这一页
    func retry(_ shelf: SourceShelf) {
        if isSectionBroken(shelf.section) {
            Task { await refresh(section: shelf.section) }
            return
        }
        shelfLoads[shelf.id] = nil
        loadItemsIfNeeded(shelf)
    }

    /// 清单本身还列不列得出来：B 站没登录 / 接口失败就不列，Dia 读不到标签页时「打开的网址」也没有
    private func isSectionBroken(_ section: SourceSection) -> Bool {
        switch section {
        case .bilibili:
            if case .loggedIn = bilibiliState {
                return false
            }
            return true
        case .dia:
            if case .unavailable = diaState {
                return true
            }
            return false
        }
    }

    /// 登录页关掉后重查
    func recheckBilibiliLogin() async -> Bool {
        shelfLoads.removeAll()
        await load(section: .bilibili, force: true)
        if case .loggedIn = bilibiliState {
            return true
        }
        return false
    }

    func invalidateLibraryMemo() {
        existingMemo.removeAll()
    }

    private func loadDia() async {
        applyBookmarks(loadBookmarks())
        guard !isReadingTabs else { return }
        isReadingTabs = true
        // 读过一次就留着旧数据，读完再换；只有第一次才显示加载态
        if diaState != .loaded {
            diaState = .loading
        }
        do {
            diaTabs = try await readDiaTabs()
            diaState = .loaded
        } catch {
            diaTabs = []
            diaState = .unavailable(SourceMessage.describe(error))
        }
        isReadingTabs = false
        refreshOpenTabs()
    }

    /// 书签一次投影好：顶层收藏夹各一个清单，夹里的书签（含子文件夹）是它的条目
    private func applyBookmarks(_ library: DiaBookmarkLibrary) {
        unreadableBookmarks = library.unreadable
        var shelves: [SourceShelf] = []
        var items: [String: [SourceItem]] = [:]
        var loose: [SourceItem] = []
        for root in library.roots {
            if root.isFolder {
                let bookmarks = root.allBookmarks
                guard !bookmarks.isEmpty else { continue }
                let shelf = SourceShelf(kind: .diaBookmarks(folderID: root.id), title: root.title, count: bookmarks.count)
                shelves.append(shelf)
                items[shelf.id] = bookmarks.map(SourceItem.init(bookmark:))
            } else {
                loose.append(SourceItem(bookmark: root))
            }
        }
        bookmarkShelves = shelves
        shelfBookmarkItems = items
        looseItems = loose
        hasLoadedBookmarks = true
        refreshOpenTabs()
    }

    private func loadBilibili() async {
        bilibiliState = .loading
        do {
            let account = try await bilibili.refreshAccount()
            bilibiliFolders = try await bilibili.favoriteFolders()
            bilibiliState = .loggedIn(account.uname)
        } catch {
            bilibiliFolders = []
            bilibiliState = SourceMessage.bilibiliState(after: error)
        }
    }

    private func fetch(_ shelf: SourceShelf) async {
        do {
            let videos: [BilibiliVideo]
            let tag: String
            switch shelf.kind {
            case .bilibiliWatchLater:
                videos = try await bilibili.watchLater()
                tag = ImportSourceTag.watchLater
                watchLaterCount = videos.count
            case let .bilibiliFolder(id):
                videos = try await bilibili.favoriteVideos(folderID: id)
                let name = bilibiliFolders.first { $0.id == id }?.displayName ?? "收藏夹"
                tag = ImportSourceTag.bilibiliFolder(name)
            default:
                return
            }
            shelfLoads[shelf.id] = .loaded(videos.map { SourceItem(bilibili: $0, tag: tag) })
        } catch {
            shelfLoads[shelf.id] = .failed(SourceMessage.describe(error))
            // 没登录 / 风控：整个 B 站目录的状态跟着变，界面换整页的说明
            if error is BilibiliAPIError {
                bilibiliState = SourceMessage.bilibiliState(after: error)
            }
        }
    }

    /// 「打开的网址」只算开着、但不在书签里的网址：同一个网址开了多个只算一次，本地文件等不成条目的不算。
    /// 判重用资料库同一把尺子（ImportCandidateRules.libraryKey）。
    private func refreshOpenTabs() {
        let bookmarkURLs = shelfBookmarkItems.values.flatMap(\.self) + looseItems
        let bookmarkKeys = Set(bookmarkURLs.map { ImportCandidateRules.libraryKey(for: $0.url) })
        var seen = Set<String>()
        var kept: [DiaTab] = []
        var inBookmarks = 0
        for tab in diaTabs where ImportCandidateRules.isSupported(tab.url) {
            let key = ImportCandidateRules.libraryKey(for: tab.url)
            // 与书签是同一个网址：它属于收藏夹的那一页，不在这里重复
            if bookmarkKeys.contains(key) {
                inBookmarks += 1
                continue
            }
            if seen.insert(key).inserted {
                kept.append(tab)
            }
        }
        openTabs = kept
        openTabCounts = OpenTabCounts(open: diaTabs.count, inBookmarks: inBookmarks, collected: kept.count)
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
    /// 同步发起，收尾在 finishCollect：结果写 lastReport、reportToken +1，界面据此出提示。
    func collect(_ items: [SourceItem]) {
        guard !runner.isRunning else { return }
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
            report.stopped = progress.skipped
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
            return .failed("\(candidate.title)：\(error.localizedDescription)")
        }
    }
}
