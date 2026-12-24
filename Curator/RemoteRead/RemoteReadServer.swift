import Foundation
import Observation

// MARK: - 启动结果（两态显式承载，与 CaptureServerStartResult 同形）

enum RemoteReadStartResult {
    /// host = 这台 Mac 在当前连接方式下对外报的地址（二维码里放的那个）。那种网此刻没连上时是 nil——
    /// 监听已经起来了，连上以后设置页重算一次就出得来
    case running(host: String?, port: Int)
    case degraded(reason: String)
}

// MARK: - 远程访问服务（编排层，FR1.1/FR1.5 · 写面 FR2.2 · 261122-android-share-capture）

/// 生命周期与数据接线：引擎管帧与准入，本类管「读什么/写什么」——读全部来自与
/// UI/MCP 同一 `WikiLibrary` 内存投影（FR1.5 同源一致性）；写面两路由同样汇入
/// 单写者：capture 经共享收录管线（WikiCaptureService 同一份编排，FR1.7），
/// move 经 `WikiLibrary.move`（与 MCP move 逐字同径）。token 读写两端共用一份
/// （A1 裁决）——「再生成」一次吊销手机浏览与手机写（FR2.3）。
/// 网络走 Tailscale 还是飞连由设置里的连接方式定（RemoteReadNetwork.swift）：监听绑全部网卡、
/// 不随网络起落重启；谁能连进来由引擎按来源地址问准入，这台 Mac 报什么地址由链路现读。
/// @Observable：设置页实时反映 running/degraded 态与当前地址（FR8 前置）。
@Observable
@MainActor
final class RemoteReadServer {
    /// 服务固定端口：紧邻回环通道 43180 但彼此独立；QR 里带端口，端侧零配置。
    static let fixedPort: UInt16 = 43181
    static let portRetryLimit = 3

    private let library: WikiLibrary
    private let tokenStore: RemoteReadTokenStore
    /// 绑定面：nil = 全部网卡（生产；谁能连进来由准入按来源地址判）；测试注入 127.0.0.1 只绑回环保持封闭
    private let bindHost: () -> String?
    private let portProvider: () -> UInt16
    /// 此刻的连接方式（设置页写 UserDefaults，这里现读）：准入在连接建立时问它，换了方式立刻生效
    private let connectionMode: @Sendable () -> RemoteReadConnectionMode
    /// 本机网卡上的 IPv4 与当前默认网卡——算这台 Mac 在当前网上的地址用。测试注入定死的
    private let addresses: @Sendable () -> [InterfaceAddress]
    private let defaultInterface: @Sendable () -> String?
    private let engine = RemoteReadEngine()
    /// 手机写面 capture 的收录编排（FR1.7 复用不重写）：生产注入 WikiCaptureService；
    /// nil = 只读语义（现役只读用例与测试不触达写路由，行为零变化）
    private let submitter: (any WikiCaptureSubmitting)?
    private let logger: any CaptureLogging
    /// Mac 上「同步」保存下来的来源列表（SourceBrowser 持有）；nil = 那个来源还没同步过。
    /// 生产由组合根注入；测试注入桩，不传就一律「没同步过」
    private let sourceSnapshots: @MainActor (SourceSection) -> SourceSnapshot?
    /// 各来源此刻的同步状态（登录过期 / 上次同步没做成），手机据此说的与 Mac 上一致；不传 = 都没事
    private let sourceStates: @MainActor (SourceSection) -> RemoteReadModels.SourceSyncState

    private(set) var runningPort: Int?
    /// 这台 Mac 在当前连接方式下对外报的地址（二维码与设置页用）；那种网此刻没连上、或没在监听时是 nil。
    /// 每次重算都现读网卡——飞连重连一次地址就变
    private(set) var advertisedHost: String?
    /// 最近一次 degraded 原因（设置页展示；running 后清除）
    private(set) var lastDegradedReason: String?

    var isRunning: Bool {
        runningPort != nil
    }

    /// 当前连接方式与它选中的链路（设置页问链路要文案）
    var mode: RemoteReadConnectionMode { connectionMode() }

    var link: any RemoteReadNetworkLink {
        connectionMode().link(addresses: addresses, defaultInterface: defaultInterface)
    }

    /// 当前生效 token（QR 载荷用）：盘上现读——再生成后即新值。
    var pairingToken: String? {
        tokenStore.currentToken()
    }

    /// 注入位：生产 bindHost = nil（全部网卡）、connectionMode 读 UserDefaults、网卡与默认网卡真读系统；
    /// 测试注入回环绑定、定死的连接方式与地址表（与 CaptureServerTests 同口径）。
    /// submitter 同为注入位：写面契约用例注入桩（created/existing/落点可控），
    /// 生产由组合根（CuratorApp）注入与回环通道同一实例。
    init(
        library: WikiLibrary,
        tokenStore: RemoteReadTokenStore,
        bindHost: @escaping () -> String? = { nil },
        portProvider: @escaping () -> UInt16 = { RemoteReadServer.fixedPort },
        connectionMode: @escaping @Sendable () -> RemoteReadConnectionMode = {
            RemoteReadConnectionMode.fromStored(UserDefaults.standard.string(forKey: RemoteReadConnectionMode.defaultsKey))
        },
        addresses: @escaping @Sendable () -> [InterfaceAddress] = { LocalAddresses.systemAddresses() },
        defaultInterface: @escaping @Sendable () -> String? = { LocalAddresses.defaultInterfaceName() },
        submitter: (any WikiCaptureSubmitting)? = nil,
        logger: any CaptureLogging = PulseCaptureLog(),
        sourceSnapshots: @escaping @MainActor (SourceSection) -> SourceSnapshot? = { _ in nil },
        sourceStates: @escaping @MainActor (SourceSection) -> RemoteReadModels.SourceSyncState = { _ in .init() }
    ) {
        self.library = library
        self.tokenStore = tokenStore
        self.bindHost = bindHost
        self.portProvider = portProvider
        self.connectionMode = connectionMode
        self.addresses = addresses
        self.defaultInterface = defaultInterface
        self.submitter = submitter
        self.logger = logger
        self.sourceSnapshots = sourceSnapshots
        self.sourceStates = sourceStates
    }

    // MARK: 生命周期（幂等）

    /// 监听不依赖当前网连没连上：那种网还没连上时照样 running，只是此刻没有可报的地址（host 为 nil）。
    /// 这样开机先起 Curator、后连 Tailscale / 飞连也不用回来重开开关。
    func start() -> RemoteReadStartResult {
        stop() // 幂等清场：旧监听不跨 start 存活
        let token = tokenStore.loadOrCreate()
        for _ in 0 ..< Self.portRetryLimit {
            guard let port = engine.bind(host: bindHost(), port: portProvider()) else { continue }
            engine.activate(
                token: token,
                admission: { [connectionMode] in connectionMode().network },
                handler: { [weak self] route, respond in
                    Task { @MainActor in
                        self?.handleRoute(route, respond: respond)
                    }
                },
                onCapture: { [weak self] parser, respond in
                    Task { @MainActor in
                        await self?.handleCapture(parser: parser, respond: respond)
                    }
                },
                onMove: { [weak self] body, respond in
                    Task { @MainActor in
                        self?.handleMove(body: body, respond: respond)
                    }
                }
            )
            runningPort = Int(port)
            lastDegradedReason = nil
            refreshAddress()
            return .running(host: advertisedHost, port: Int(port))
        }
        let reason = "端口绑定重试耗尽（\(Self.portRetryLimit) 次）"
        lastDegradedReason = reason
        return .degraded(reason: reason)
    }

    func stop() {
        engine.shutdown()
        runningPort = nil
        advertisedHost = nil
    }

    /// 重算这台 Mac 在当前网上的地址。换了连接方式、那种网连上或断开之后都要重算——
    /// 设置页开着时定时调它，二维码与地址行跟着出没
    func refreshAddress() {
        guard isRunning else {
            advertisedHost = nil
            return
        }
        advertisedHost = link.ownAddress()
    }

    /// token 再生成即吊销（FR1.4/FR2.3）：运行中换入新值；未运行只落盘（下次 start 用新值）。
    @discardableResult
    func refreshToken() -> String {
        let token = tokenStore.regenerate()
        if isRunning {
            engine.updateToken(token)
        }
        return token
    }

    // MARK: 路由分发（MainActor：WikiLibrary 同源投影，FR1.5/NFR2）

    private func handleRoute(
        _ route: RemoteReadRouter.Route,
        respond: @Sendable (Int, String, Data) -> Void
    ) {
        switch route {
        case .tree:
            respondTree(respond)
        case let .items(dir, page, pageSize, filter):
            respondItems(dir: dir, page: page, pageSize: pageSize, filter: filter, respond: respond)
        case let .item(id):
            respondItem(id: id, respond: respond)
        case let .search(query, page, pageSize):
            respondSearch(query: query, page: page, pageSize: pageSize, respond: respond)
        case let .image(id, _):
            respondImage(id: id, respond: respond)
        case .tags:
            respondTags(respond)
        case .sidebar:
            respondSidebar(respond)
        case .sources:
            respondSources(respond)
        case let .sourceItems(source, shelf, page, pageSize):
            respondSourceItems(source: source, shelf: shelf, page: page, pageSize: pageSize, respond: respond)
        case .wikiPages:
            respondJSON(RemoteReadModels.WikiPagesResponse(pages: library.pages.map(RemoteReadModels.wikiPageSummary)), respond)
        case let .wikiPage(slug):
            respondWikiPage(slug: slug, respond: respond)
        case .capture, .move:
            // 写路由由引擎收体接管（onCapture/onMove），不经此分发——不可达防御位：
            // 如若抵达，回 404 收线，绝不让连接悬挂
            respond(404, "application/json", RemoteReadResponses.notFoundBody)
        }
    }

    /// 目录树（FR1.2）：WikiTree 同口径——_inbox 不入树，count 含子目录。
    private func respondTree(_ respond: @Sendable (Int, String, Data) -> Void) {
        let response = RemoteReadModels.TreeResponse(
            nodes: library.tree.map(RemoteReadModels.treeNode(from:))
        )
        respondJSON(response, respond)
    }

    /// 条目列表（FR1.2/FR1.3/FR4.1）：dir=nil 全部（含 _inbox，与 UI scope .all 同语义）；
    /// 目录过滤复用 WikiQuery.directoryMatches（含子目录）；过滤与分页正交——
    /// 先过滤后分页（total = 过滤后全集计数）；分页口径 50/200。
    private func respondItems(
        dir: String?,
        page: Int,
        pageSize: Int,
        filter: RemoteReadRouter.ItemFilter?,
        respond: @Sendable (Int, String, Data) -> Void
    ) {
        var scoped: [WikiItem] = if let dir {
            library.items.filter { WikiQuery.directoryMatches($0.path, directory: dir) }
        } else {
            library.items
        }
        if let filter {
            scoped = scoped.filter(filter.matches)
        }
        let (slice, meta) = RemoteReadModels.paginate(scoped, page: page, pageSize: pageSize)
        let response = RemoteReadModels.ItemsResponse(
            items: slice.map(RemoteReadModels.summary(of:)),
            page: meta
        )
        respondJSON(response, respond)
    }

    /// 标签全集（FR4.1）：扫描 items 内存投影聚合计数，count 降序
    /// （同数按字典序，纯函数 tagCounts）——与列表同源，无第二事实来源。
    private func respondTags(_ respond: @Sendable (Int, String, Data) -> Void) {
        let response = RemoteReadModels.TagsResponse(
            tags: RemoteReadModels.tagCounts(of: library.items)
        )
        respondJSON(response, respond)
    }

    /// 侧栏结构（2026-11-29，手机抽屉与 Mac 侧栏同构）：scopes 五项按 Mac 侧栏自上而下的次序
    /// （全部 / 星标 / 待整理 / B 站 / Dia），计数取同一投影（来源目录那两行不带计数，同 Mac 侧栏）；
    /// 「目录」组 = tree 同口径（_inbox 不入树，count 含子目录）；「标签」组 = topTags（最多 12 个）。
    /// 全部来自内存投影，纯函数组装。
    private func respondSidebar(_ respond: @Sendable (Int, String, Data) -> Void) {
        let response = RemoteReadModels.sidebarResponse(
            items: library.items,
            tree: library.tree,
            topTags: library.topTags,
            starredCount: library.starredCount,
            inboxCount: library.inboxCount,
            wikiPageCount: library.pages.count
        )
        respondJSON(response, respond)
    }

    /// 一页 Wiki（2026-12-01）：没有这一页 → 404（同构）
    private func respondWikiPage(slug: String, respond: @Sendable (Int, String, Data) -> Void) {
        guard let page = library.page(slug: slug) else {
            respond(404, "application/json", RemoteReadResponses.notFoundBody)
            return
        }
        // 先在主线程把引用到的标题取齐，渲染函数只读这张表
        let titles = Dictionary(uniqueKeysWithValues: page.itemRefs.compactMap { id in
            library.item(id: id).map { (id, $0.title) }
        })
        respondJSON(RemoteReadModels.wikiPageResponse(page) { titles[$0] }, respond)
    }

    /// 来源列表（2026-11-29）：B 站 / Dia 各有没有保存的列表、有哪些清单——读的是 Mac 上「同步」
    /// 保存下来的快照（SourceBrowser 持有），不是库条目
    private func respondSources(_ respond: @Sendable (Int, String, Data) -> Void) {
        respondJSON(RemoteReadModels.sourcesResponse(snapshots: sourceSnapshots, states: sourceStates), respond)
    }

    /// 某一页清单的条目（2026-11-29）：同样读保存的快照；每条带上这一刻在不在库里（按同一链接找）。
    /// 那个来源没同步过、或清单不存在 → 404。分页口径同条目列表（50/200）
    private func respondSourceItems(
        source: SourceSection,
        shelf: String,
        page: Int,
        pageSize: Int,
        respond: @Sendable (Int, String, Data) -> Void
    ) {
        guard let shelfItems = sourceSnapshots(source)?.shelves.first(where: { $0.shelf.id == shelf })?.items else {
            return respond(404, "application/json", RemoteReadResponses.notFoundBody)
        }
        let summaries = shelfItems.map { item in
            RemoteReadModels.sourceItemSummary(
                item,
                libraryItem: library.find(canonicalKey: ImportCandidateRules.libraryKey(for: item.url))
            )
        }
        let (slice, meta) = RemoteReadModels.paginate(summaries, page: page, pageSize: pageSize)
        respondJSON(RemoteReadModels.SourceItemsResponse(items: Array(slice), page: meta), respond)
    }

    /// 条目详情（FR1.2）：frontmatter 元数据 + 正文 markdown；不存在 → 404。
    private func respondItem(
        id: String,
        respond: @Sendable (Int, String, Data) -> Void
    ) {
        guard let item = library.item(id: id) else {
            return respond(404, "application/json", RemoteReadResponses.notFoundBody)
        }
        respondJSON(RemoteReadModels.detail(of: item), respond)
    }

    /// 搜索（FR1.3/FR3）：Mac 端执行——WikiQuery 权重语义（标题 100/标签 60/
    /// 链接 40/描述 30/正文 10，多词 AND），分页不受 MCP search 100 条截断约束。
    private func respondSearch(
        query: String,
        page: Int,
        pageSize: Int,
        respond: @Sendable (Int, String, Data) -> Void
    ) {
        let ranked = WikiQuery.filtered(library.items, scope: .all, query: query)
        let (slice, meta) = RemoteReadModels.paginate(ranked, page: page, pageSize: pageSize)
        let response = RemoteReadModels.SearchResponse(
            items: slice.map(RemoteReadModels.summary(of:)),
            page: meta
        )
        respondJSON(response, respond)
    }

    /// 图片字节（FR1.2/FR4.1）：只读库内路径（images/<id>.<ext>，经 FileStore
    /// 安全化解析）；无本地图/不可读 → 404。远程封面 URL 随 JSON 下发不经此端点（NFR4）。
    private func respondImage(
        id: String,
        respond: @Sendable (Int, String, Data) -> Void
    ) {
        guard let payload = library.imageData(id: id) else {
            return respond(404, "application/json", RemoteReadResponses.notFoundBody)
        }
        respond(200, payload.contentType, payload.data)
    }

    private func respondJSON(
        _ value: some Codable & Sendable,
        _ respond: @Sendable (Int, String, Data) -> Void
    ) {
        guard let data = try? JSONEncoder().encode(value) else {
            return respond(500, "application/json", RemoteReadResponses.serverErrorBody)
        }
        respond(200, "application/json", data)
    }

    // MARK: 手机写面（FR2.2 · 261122-android-share-capture，MainActor）

    /// POST /api/v1/capture：token + 通道头已由引擎收口，这里只做转接——
    /// 收体完成的解析器交共享收录管线（与回环 /capture 同一份编排、同一份
    /// 响应字节，FR1.7/FR1.3；5s 预算与「回 500 但已入库」合法终态语义同回环面，NFR2）。
    private func handleCapture(
        parser: MultipartParser,
        respond: @escaping @Sendable (Int, String, Data) -> Void
    ) async {
        guard let submitter else {
            // 只读装配（无 submitter 注入）不会出现在生产组合根——如实 500 不吞错
            return respond(500, "application/json", RemoteReadResponses.serverErrorBody)
        }
        await CaptureRequestPipeline.orchestrate(
            parser: parser,
            submitter: submitter,
            logger: logger
        ) { status, body in
            respond(status, "application/json", body)
        }
    }

    /// POST /api/v1/move（FR2.2）：移动语义逐字对齐 MCP move 工具——
    /// id 形状先挡（8 位小写 hex）→ destDir 非空 → 条目存在（404）→
    /// `WikiLibrary.move`（相对根/不存在则创建=唯一建目录口子/id 恒定）。
    /// 绝对路径显式拒绝（FR2.2 文档语义）：sanitizedDirectory 会剥前导斜杠
    /// （宽容相对化），写面在入口先挡；`..` 由 FileStore 的 unsafePath 分支挡（→400）。
    private func handleMove(
        body: Data,
        respond: @Sendable (Int, String, Data) -> Void
    ) {
        guard let request = try? JSONDecoder().decode(RemoteReadModels.MoveRequest.self, from: body),
              RemoteReadRouter.isItemID(request.id),
              !request.destDir.trimmingCharacters(in: .whitespaces).isEmpty,
              !request.destDir.hasPrefix("/")
        else {
            return respond(400, "application/json", RemoteReadResponses.badRequestBody)
        }
        guard library.item(id: request.id) != nil else {
            return respond(404, "application/json", RemoteReadResponses.notFoundBody)
        }
        do {
            let moved = try library.move(id: request.id, toDirectory: request.destDir)
            respondJSON(RemoteReadModels.MoveResult(moved: true, path: moved.path), respond)
        } catch let error as FileStoreError {
            switch error {
            case .unsafePath:
                respond(400, "application/json", RemoteReadResponses.badRequestBody)
            case .notFound, .missingPath:
                respond(404, "application/json", RemoteReadResponses.notFoundBody)
            }
        } catch {
            respond(500, "application/json", RemoteReadResponses.serverErrorBody)
        }
    }
}

// MARK: - 图片字节载荷

/// 库内图片读取结果：字节 + 依扩展名推导的 Content-Type（白名单外按二进制流下发）。
nonisolated struct RemoteReadImageData: Sendable {
    let data: Data
    let contentType: String

    static func contentType(forImageRef ref: String) -> String {
        let ext = (ref as NSString).pathExtension.lowercased()
        switch ext {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        default: return "application/octet-stream"
        }
    }
}
