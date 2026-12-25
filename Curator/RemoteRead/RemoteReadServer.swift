import Foundation
import Observation
import RemoteLinkCore
import RemoteLinkHost

/// 正在听的一个地址（设置页展示）
struct RemoteReadAddress: Equatable, Identifiable {
    let network: String
    let url: String

    var id: String {
        url
    }
}

// MARK: - 远程访问服务（编排层，FR1.1/FR1.5 · 写面 FR2.2 · 261122-android-share-capture）

/// 生命周期与数据接线：引擎管帧与准入，本类管「读什么/写什么」——读全部来自与
/// UI/MCP 同一 `WikiLibrary` 内存投影（FR1.5 同源一致性）；写面两路由同样汇入
/// 单写者：capture 经共享收录管线（WikiCaptureService 同一份编排，FR1.7），
/// move 经 `WikiLibrary.move`（与 MCP move 逐字同径）。token 读写两端共用一份
/// （A1 裁决）——「再生成」一次吊销手机浏览与手机写（FR2.3）。
/// @Observable：设置页实时反映 running/degraded 态（FR8 前置）。
@Observable
@MainActor
final class RemoteReadServer {
    /// 服务固定端口：紧邻回环通道 43180 但彼此独立；QR 里带端口，端侧零配置。
    static let fixedPort = 43181

    private let library: WikiLibrary
    private let tokenStore: RemoteReadTokenStore
    private let networks: [any LinkNetwork]
    private let port: Int
    /// 手机写面 capture 的收录编排（FR1.7 复用不重写）：生产注入 WikiCaptureService；
    /// nil = 只读语义（现役只读用例与测试不触达写路由，行为零变化）
    private let submitter: (any WikiCaptureSubmitting)?
    private let logger: any CaptureLogging
    /// Mac 上「同步」保存下来的来源列表（SourceBrowser 持有）；nil = 那个来源还没同步过。
    /// 生产由组合根注入；测试注入桩，不传就一律「没同步过」
    private let sourceSnapshots: @MainActor (SourceSection) -> SourceSnapshot?
    /// 各来源此刻的同步状态（登录过期 / 上次同步没做成），手机据此说的与 Mac 上一致；不传 = 都没事
    private let sourceStates: @MainActor (SourceSection) -> RemoteReadModels.SourceSyncState

    @ObservationIgnored private lazy var link = makeLink()
    /// 开关现在要的是开还是关。link 的启停是异步的，排队中的旧一下轮到时与它不符就跳过
    @ObservationIgnored private var wanted = false
    /// 把 link 的状态搬到下面几个可观察属性上
    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private var lastStep: Task<Void, Never>?

    private var bindings: [RemoteLinkHost.Binding] = []
    /// 配对码文字（设置页出二维码），在听的时候才有
    private(set) var pairingCode: String?
    /// 当前生效 token，还没生成过是 nil
    private(set) var pairingToken: String?
    /// 没听成（或有的地址没听成）的原因，设置页展示
    private(set) var lastDegradedReason: String?

    var isRunning: Bool {
        !bindings.isEmpty
    }

    var runningPort: Int? {
        bindings.first?.endpoint.port
    }

    var addresses: [RemoteReadAddress] {
        bindings.map { RemoteReadAddress(network: Self.title(of: $0.network), url: "http://\($0.endpoint)") }
    }

    /// networks / port 是注入位：生产三种网都听；测试给 LoopbackNetwork 和 0，绑回环随机端口。
    /// submitter 同为注入位：写面契约用例注入桩（created/existing/落点可控），
    /// 生产由组合根（CuratorApp）注入与回环通道同一实例。
    init(
        library: WikiLibrary,
        tokenStore: RemoteReadTokenStore,
        networks: [any LinkNetwork] = [TailscaleNetwork(), PrivateTunnelNetwork(), LocalAreaNetwork()],
        port: Int = RemoteReadServer.fixedPort,
        submitter: (any WikiCaptureSubmitting)? = nil,
        logger: any CaptureLogging = PulseCaptureLog(),
        sourceSnapshots: @escaping @MainActor (SourceSection) -> SourceSnapshot? = { _ in nil },
        sourceStates: @escaping @MainActor (SourceSection) -> RemoteReadModels.SourceSyncState = { _ in .init() }
    ) {
        self.library = library
        self.tokenStore = tokenStore
        self.networks = networks
        self.port = port
        self.submitter = submitter
        self.logger = logger
        self.sourceSnapshots = sourceSnapshots
        self.sourceStates = sourceStates
        pairingToken = tokenStore.currentToken()
    }

    private func makeLink() -> HostLink {
        HostLink(
            options: .init(port: port, networks: networks),
            listeners: RemoteReadListeners(
                handler: { [weak self] route, respond in
                    Task { @MainActor in
                        await self?.handleRoute(route, respond: respond)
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
            ),
            tokens: tokenStore
        )
    }

    // MARK: 生命周期（幂等）

    /// 返回时还没听上，看 isRunning / lastDegradedReason。之后换网、换地址自己跟上，直到 stop
    func start() {
        guard !wanted else { return }
        wanted = true
        enqueue { [weak self, link] in
            guard self?.wanted == true else { return }
            await link.start()
            self?.watch()
        }
    }

    func stop() {
        guard wanted else { return }
        wanted = false
        watcher?.cancel()
        watcher = nil
        show([], code: nil, reason: nil)
        enqueue { [weak self, link] in
            guard self?.wanted != true else { return }
            await link.stop()
        }
    }

    private func watch() {
        guard wanted, watcher == nil else { return }
        watcher = Task { [weak self, link] in
            for await state in link.states {
                await self?.apply(state)
            }
        }
    }

    /// token 再生成即吊销（FR1.4/FR2.3）：断开所有连接，用新 token 重新听；未运行只落盘。
    @discardableResult
    func refreshToken() -> Task<Void, Never> {
        enqueue { [weak self, link] in
            do {
                try await link.rotateToken()
            } catch {
                self?.lastDegradedReason = Self.describe(.tokenStore(String(describing: error)))
            }
            self?.pairingToken = self?.tokenStore.currentToken()
        }
    }

    @discardableResult
    private func enqueue(_ step: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = lastStep
        let task = Task {
            await previous?.value
            await step()
        }
        lastStep = task
        return task
    }

    // MARK: 状态（link → 设置页）

    private func apply(_ state: HostState) async {
        guard !Task.isCancelled else { return }
        switch state {
        case .stopped:
            show([], code: nil, reason: nil)
        case let .listening(bindings, failures):
            let pairing = try? await link.pairing()
            guard !Task.isCancelled else { return }
            pairingToken = pairing?.token
            show(bindings, code: pairing.map(PairingCode.encode), reason: failures.isEmpty ? nil : Self.describe(.listenFailed(failures)))
        case let .unavailable(problem):
            show([], code: nil, reason: Self.describe(problem))
        }
    }

    private func show(_ bindings: [RemoteLinkHost.Binding], code: String?, reason: String?) {
        self.bindings = bindings
        pairingCode = code
        lastDegradedReason = reason
    }

    private static func title(of network: NetworkID) -> String {
        switch network {
        case .tailscale: "Tailscale"
        case .tunnel: "飞连等 VPN"
        case .lan: "局域网"
        default: "本机"
        }
    }

    private static func describe(_ problem: HostProblem) -> String {
        switch problem {
        case .noAddress:
            "没有连上可用的网络——请连上 Tailscale、飞连或局域网，连上后自动开始监听"
        case let .listenFailed(failures):
            failures.map { "\(title(of: $0.network)) \($0.address) 听不了：\($0.reason)" }.joined(separator: "\n")
        case let .tokenStore(reason):
            "访问 token 读写失败：\(reason)"
        }
    }

    // MARK: 路由分发（MainActor：WikiLibrary 同源投影，FR1.5/NFR2）

    private func handleRoute(
        _ route: RemoteReadRouter.Route,
        respond: @Sendable (Int, String, Data) -> Void
    ) async {
        switch route {
        case .tree:
            respondTree(respond)
        case let .items(dir, page, pageSize, filter):
            respondItems(dir: dir, page: page, pageSize: pageSize, filter: filter, respond: respond)
        case let .item(id):
            respondItem(id: id, respond: respond)
        case let .search(query, page, pageSize):
            await respondSearch(query: query, page: page, pageSize: pageSize, respond: respond)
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
    ) async {
        let ranked = await WikiQuery.search(library.items, query: query)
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
            case .duplicate:
                // 只有新建会报这个，移动走不到；真走到了就是服务端的错
                respond(500, "application/json", RemoteReadResponses.serverErrorBody)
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
