import CryptoKit
import Foundation
import Network
import Security

// MARK: - 启动结果（W3 状态机终态，entities.md CaptureServerStartResult）

/// 两态显式承载：running 携带已写盘的通道目录；degraded 承载原因——
/// 目录不写、通道关闭、主应用进程内收录不受影响（BR3.4/NFR5.2）。
enum CaptureServerStartResult {
    case running(ChannelDirectory)
    case degraded(reason: String)
}

// MARK: - 通道准入凭据（NFR7.9）

/// 启动期一次性生成：SecRandomCopyBytes 32 字节（256bit ≥ 契约的 128bit 下限），
/// hex 编码进 X-Curator-Token 比对基与 channel.json——零配对改造（2026-11-20）后
/// 这枚主 token 只守 /mcp（改删整个库的口子）；/health 与 /capture 走零配对准入
/// （Host 校验 + X-Curator 通道头）。每次 start 重新生成（轮换）。
nonisolated enum CaptureToken {
    static func generate() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        // 系统熵源不可用属启动级故障：静默降级到弱 token 反而扩大攻击面，宁可停
        precondition(status == errSecSuccess, "SecRandomCopyBytes 失败: \(status)")
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

/// SHA-256 定长摘要域上的 XOR 折叠比较：长度差异先归一到 32 字节摘要，
/// 无早退分支——时序不泄露匹配进度（BR3.5 恒定时间要求）。
nonisolated enum TokenComparison {
    static func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let left = SHA256.hash(data: Data(a.utf8))
        let right = SHA256.hash(data: Data(b.utf8))
        var difference: UInt8 = 0
        for (x, y) in zip(left, right) {
            difference |= x ^ y
        }
        return difference == 0
    }
}

// MARK: - HTTP wire 响应（C4 / R-03 定序）

/// 响应构造的唯一出口。为什么手写 HTTP/1.1 帧：服务端 NWProtocolHTTP 的
/// 体分发语义无法保证「413 先回再断连」的定序与收体阶段的流式喂入，
/// Content-Length-only 的极小帧面（无 chunked/无 keep-alive）十来行即闭环。
nonisolated enum HTTPResponses {
    /// 401 同构响应（BR3.5）：缺失与错误 token 走同一构造——
    /// 状态行/头/正文全部来自同一份字节，客户端无从区分两种形态（防探测）。
    static let unauthorizedBody = Data(#"{"error":"unauthorized"}"#.utf8)

    static let badRequestBody = Data(#"{"error":"bad-payload"}"#.utf8)
    static let tooLargeBody = Data(#"{"error":"payload-too-large"}"#.utf8)
    static let serverErrorBody = Data(#"{"error":"server-error"}"#.utf8)
    static let notFoundBody = Data(#"{"error":"not-found"}"#.utf8)
    static let okBody = Data("ok".utf8)

    static func make(status: Int, reason: String, contentType: String, body: Data) -> Data {
        let head = "HTTP/1.1 \(status) \(reason)\r\n"
            + "Content-Type: \(contentType)\r\n"
            + "Content-Length: \(body.count)\r\n"
            + "Connection: close\r\n"
            + "\r\n"
        return Data(head.utf8) + body
    }

    static func unauthorized() -> Data {
        make(status: 401, reason: "Unauthorized", contentType: "application/json", body: unauthorizedBody)
    }

    static func badRequest() -> Data {
        make(status: 400, reason: "Bad Request", contentType: "application/json", body: badRequestBody)
    }

    static func tooLarge() -> Data {
        make(status: 413, reason: "Payload Too Large", contentType: "application/json", body: tooLargeBody)
    }

    static func serverError() -> Data {
        make(status: 500, reason: "Internal Server Error", contentType: "application/json", body: serverErrorBody)
    }

    static func notFound() -> Data {
        make(status: 404, reason: "Not Found", contentType: "application/json", body: notFoundBody)
    }

    static func ok() -> Data {
        make(status: 200, reason: "OK", contentType: "text/plain", body: okBody)
    }

    /// /mcp 回写：有响应体 = 200 JSON；通知类消息无响应体 = 204
    static func mcpReply(_ body: Data?) -> Data {
        guard let body else {
            return make(status: 204, reason: "No Content", contentType: "application/json", body: Data())
        }
        return make(status: 200, reason: "OK", contentType: "application/json", body: body)
    }

    static func captureOutcome(_ status: Int, body: Data) -> Data {
        make(status: status, reason: status == 200 ? "OK" : "Internal Server Error",
             contentType: "application/json", body: body)
    }
}

// MARK: - 引擎（NWListener + 连接处理，队列封闭状态）

/// /capture 请求收体完成后移交编排层的两件东西：
/// 已喂完体的解析器（finish 归 MainActor）+ 回写响应的线程安全闭包。
/// respond 标 @escaping：编排层会把它带进异步处理链（5s 预算/转接）后才回写。
typealias CaptureHandler =
    @Sendable (MultipartParser, @escaping @Sendable (Int, Data) -> Void) -> Void

/// /mcp 请求收体完成后移交编排层：一条 JSON-RPC 消息原文 + 回写闭包。
/// 回写 nil = 通知类消息无响应体（204）。
typealias MCPHandler =
    @Sendable (Data, @escaping @Sendable (Data?) -> Void) -> Void

/// 网络面引擎：状态全部封闭在自有串行队列上（NWConnection 既定用法），
/// @unchecked Sendable 的唯一理由就是这个队列封闭约定。
final nonisolated class CaptureServerEngine: @unchecked Sendable {
    /// 请求头大小上限：头是文本小输入，超过即是恶意/坏流，快速失败防慢速占内存。
    static let headLimitBytes = 16 * 1024
    /// 收体前的总量闸门：payload 1MB + image 10MB + 帧开销——超了连读都不读，
    /// 直接 413（R-03：先回 413 再断连；「超限读满即断」的更早形态）。
    private static let bodyLimitBytes =
        MultipartParser.imageByteLimit + MultipartParser.payloadByteLimit + 4096
    /// /mcp 单条 JSON-RPC 上限：create/update 的正文是 markdown 文本，4MB 足够
    static let mcpBodyLimitBytes = 4 * 1024 * 1024

    let queue = DispatchQueue(label: "dev.curator.capture-server")
    private var listener: NWListener?
    private var connections: [Connection] = []
    /// 已绑端口：Host 头校验的比对基——只认 `127.0.0.1` 或 `127.0.0.1:<port>`
    private(set) var boundPort: UInt16?
    private var token = ""
    private var onCapture: CaptureHandler?
    private var onMCP: MCPHandler?

    /// 绑定 127.0.0.1:port（0=系统随机），阻塞至 ready/failed；失败返回 nil 由上层重试。
    func bind(port: UInt16) -> UInt16? {
        let parameters = NWParameters.tcp
        // 只绑回环（BR3.4/NFR7.7）：requiredLocalEndpoint 在内核层排除对外网卡
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: "127.0.0.1",
            port: port == 0 ? .any : NWEndpoint.Port(rawValue: port) ?? .any
        )
        guard let listener = try? NWListener(using: parameters) else { return nil }

        let semaphore = DispatchSemaphore(value: 0)
        // 为什么 box：stateUpdateHandler 是 @Sendable 闭包，局部 var 捕获可变状态
        // 过不了并发检查；信号量已提供 happens-before，box 只做单向出栈
        final class PortBox: @unchecked Sendable {
            var value: UInt16?
        }
        let box = PortBox()
        listener.stateUpdateHandler = { [weak listener] state in
            switch state {
            case .ready:
                box.value = listener?.port?.rawValue
                semaphore.signal()
            case .failed, .cancelled:
                semaphore.signal()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            // listener.start(queue:) 后回调已在本队列——直接入队保持顺序
            self?.queue.async { self?.accept(connection) }
        }
        listener.start(queue: queue)

        // 为什么阻塞等待：start 的契约是同步返回两态终态，绑定成败只有这一个
        // 汇合点；上限 2s 防止极端场景拖死启动路径
        guard semaphore.wait(timeout: .now() + 2) == .success, let port = box.value else {
            listener.cancel()
            return nil
        }
        queue.sync {
            self.listener = listener
            self.boundPort = port
        }
        return port
    }

    /// 鉴权基与 /capture 编排回调就位（bind 成功后由 CaptureServer 调用）。
    func activate(
        token: String,
        onMCP: MCPHandler? = nil,
        onCapture: @escaping CaptureHandler
    ) {
        queue.sync {
            self.token = token
            self.onMCP = onMCP
            self.onCapture = onCapture
        }
    }

    func shutdown() {
        queue.sync {
            connections.forEach { $0.socket.cancel() }
            connections.removeAll()
            listener?.cancel()
            listener = nil
            boundPort = nil
            token = ""
            onMCP = nil
        }
    }

    // MARK: 连接与路由（全部在 queue 上执行）

    private func accept(_ socket: NWConnection) {
        let connection = Connection(socket: socket, engine: self)
        connections.append(connection)
        connection.start()
    }

    func remove(_ connection: Connection) {
        connection.socket.cancel()
        connections.removeAll { $0 === connection }
    }

    /// 通道头校验（零配对改造，2026-11-20）：/health 与 /capture 的唯一准入——
    /// 必带 `X-Curator: 1`。它不是秘密，是「浏览器网页发不出」的结构性门槛：
    /// form 提交无法携带自定义头；fetch 带自定义头必先 CORS 预检，本服务端不回
    /// 预检（OPTIONS 落 default 404），预检失败则实际请求根本不发出。两条路都把
    /// 「任意网页免预检投毒 multipart（安全名单 content-type，无自定义头即直达）」
    /// 挡在发不出/过不来。真正的本机进程本可读 channel.json，对它无秘密可言。
    func hasChannelHeader(_ headers: [String: String]) -> Bool {
        headers["x-curator"] == "1"
    }

    /// Host 头校验：只认 `127.0.0.1` 或 `127.0.0.1:<boundPort>`。DNS rebinding
    /// 攻击里浏览器按「同源」发请求、任意头发得出，唯独 Host 带的是攻击者域名——
    /// 此校验即 rebinding 防线；对本机直连进程（curl 等）恒为回环形态零影响。
    /// 对全部路由生效（含 /mcp）。
    /// 措辞注意：不得出现出网符号字面量——NFR7.7 守卫用例对本目录做裸 contains 扫描。
    func isLocalHostHeader(_ host: String?) -> Bool {
        guard let host, !host.isEmpty else { return false }
        return host == "127.0.0.1" || host == "127.0.0.1:\(boundPort ?? 0)"
    }

    /// 只认主 token（channel.json 里那枚，仅本用户可读）：/mcp 能改删整个资料库，
    /// 收录通道（浏览器扩展/分享扩展）的零配对准入只够 /capture，不许借道 MCP。
    func authorizedMain(_ requestToken: String?) -> Bool {
        guard !token.isEmpty, let requestToken else { return false }
        return TokenComparison.constantTimeEquals(token, requestToken)
    }

    func handleHead(_ head: String, bodyPrefix: Data, connection: Connection) {
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.first?.components(separatedBy: " ") ?? []
        guard requestLine.count >= 2 else {
            return respondAndClose(HTTPResponses.badRequest(), on: connection)
        }
        let method = requestLine[0].uppercased()
        let path = requestLine[1]

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }

        // 准入先于路由与错误细分：四类拒绝（Host 异常/通道头缺失/通道头错值/
        // mcp token 缺失或错误）全部同一份 401 字节——外部无从区分拒绝原因（BR3.5）
        guard isLocalHostHeader(headers["host"]) else {
            return respondAndClose(HTTPResponses.unauthorized(), on: connection)
        }

        switch (method, path) {
        case ("GET", "/health"):
            guard hasChannelHeader(headers) else {
                return respondAndClose(HTTPResponses.unauthorized(), on: connection)
            }
            respondAndClose(HTTPResponses.ok(), on: connection)
        case ("POST", "/capture"):
            guard hasChannelHeader(headers) else {
                return respondAndClose(HTTPResponses.unauthorized(), on: connection)
            }
            beginCaptureBody(headers: headers, bodyPrefix: bodyPrefix, connection: connection)
        case ("POST", "/mcp"):
            guard authorizedMain(headers["x-curator-token"]) else {
                return respondAndClose(HTTPResponses.unauthorized(), on: connection)
            }
            beginMCPBody(headers: headers, bodyPrefix: bodyPrefix, connection: connection)
        default:
            respondAndClose(HTTPResponses.notFound(), on: connection)
        }
    }

    private func beginCaptureBody(headers: [String: String], bodyPrefix: Data, connection: Connection) {
        guard let contentType = headers["content-type"],
              contentType.lowercased().contains("multipart/form-data"),
              let contentLength = Int(headers["content-length"] ?? ""), contentLength >= 0
        else {
            return respondAndClose(HTTPResponses.badRequest(), on: connection)
        }
        guard contentLength <= Self.bodyLimitBytes else {
            // 头部即可判超限：体一字节不读（不缓存不落盘），先回 413 再断连（R-03）
            return respondAndClose(HTTPResponses.tooLarge(), on: connection)
        }
        connection.beginBody(
            contentLength: contentLength,
            parser: MultipartParser(contentType: contentType),
            prefix: bodyPrefix
        )
    }

    private func beginMCPBody(headers: [String: String], bodyPrefix: Data, connection: Connection) {
        guard let contentLength = Int(headers["content-length"] ?? ""), contentLength > 0 else {
            return respondAndClose(HTTPResponses.badRequest(), on: connection)
        }
        guard contentLength <= Self.mcpBodyLimitBytes else {
            return respondAndClose(HTTPResponses.tooLarge(), on: connection)
        }
        connection.beginRawBody(contentLength: contentLength, prefix: bodyPrefix)
    }

    /// /mcp 收体完成 → 移交编排层（MainActor 上的应用内 MCP 服务）。
    func handoffMCP(_ connection: Connection, body: Data) {
        guard let handler = onMCP else {
            return respondAndClose(HTTPResponses.notFound(), on: connection)
        }
        handler(body) { [weak self] reply in
            self?.queue.async {
                self?.respondAndClose(HTTPResponses.mcpReply(reply), on: connection)
            }
        }
    }

    /// 收体完成 → 移交编排层（MainActor）；引擎不再读这条连接。
    func handoffToOrchestrator(_ connection: Connection) {
        guard let parser = connection.parser else { return }
        let handler = onCapture
        queue.async { [weak self] in
            guard let self, let handler else {
                self?.remove(connection)
                return
            }
            handler(parser) { [weak self] status, body in
                // 编排层在 MainActor 调这个闭包——回写必须落回引擎队列
                self?.queue.async {
                    self?.respondAndClose(
                        HTTPResponses.captureOutcome(status, body: body), on: connection
                    )
                }
            }
        }
    }

    /// 写完整响应后才 cancel（send 完成回调里关）——「先回再断」的定序保证（R-03）。
    func respondAndClose(_ response: Data, on connection: Connection) {
        connection.finished = true
        connection.socket.send(
            content: response,
            contentContext: .defaultMessage,
            isComplete: true,
            completion: .contentProcessed { [weak self, weak connection] _ in
                guard let self, let connection else { return }
                queue.async { self.remove(connection) }
            }
        )
    }
}

// MARK: - 单连接（状态封闭在引擎队列）

/// 一条已接受连接的读取状态机：head（到 \r\n\r\n）→ body（按 Content-Length 流式喂解析器）。
final nonisolated class Connection: @unchecked Sendable {
    let socket: NWConnection
    /// 响应已定（写回中或已写回）：此后不再读也不再喂——单请求单响应的终结位。
    var finished = false
    private weak var engine: CaptureServerEngine?
    private var headBuffer = Data()
    private var bodyRemaining = 0
    private(set) var parser: MultipartParser?
    /// /mcp 的原样收体缓冲（JSON 文本，不走 multipart 解析）
    private var rawBody: Data?

    /// 是否已过头部进入收体阶段（multipart 或原样体）
    private var inBodyPhase: Bool {
        parser != nil || rawBody != nil
    }

    init(socket: NWConnection, engine: CaptureServerEngine) {
        self.socket = socket
        self.engine = engine
    }

    func start() {
        guard let engine else { return }
        socket.stateUpdateHandler = { [weak self, weak engine] state in
            guard let self, let engine else { return }
            switch state {
            case .ready:
                receiveNext()
            case .failed, .cancelled:
                engine.remove(self)
            default:
                break
            }
        }
        socket.start(queue: engine.queue)
    }

    func beginBody(contentLength: Int, parser: MultipartParser, prefix: Data) {
        bodyRemaining = contentLength
        self.parser = parser
        consume(prefix)
    }

    func beginRawBody(contentLength: Int, prefix: Data) {
        bodyRemaining = contentLength
        rawBody = Data(capacity: contentLength)
        consume(prefix)
    }

    // MARK: 私有（引擎队列上下文）

    private func receiveNext() {
        socket.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self, let engine, !finished else { return }
            if let data, !data.isEmpty {
                consume(data)
                // consume 内可能已回响应（401/413/404）或已移交编排——都不再续读
                guard !finished, error == nil, bodyRemaining > 0 || !inBodyPhase else {
                    if error != nil {
                        engine.remove(self)
                    }
                    return
                }
                receiveNext()
            } else if error != nil || isComplete {
                engine.remove(self)
            } else {
                receiveNext()
            }
        }
    }

    private func consume(_ chunk: Data) {
        if !inBodyPhase {
            headBuffer.append(chunk)
            if let range = headBuffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(data: headBuffer[..<range.lowerBound], encoding: .utf8) ?? ""
                let prefix = Data(headBuffer[range.upperBound...])
                headBuffer.removeAll()
                engine?.handleHead(head, bodyPrefix: prefix, connection: self)
            } else if headBuffer.count > CaptureServerEngine.headLimitBytes {
                engine?.respondAndClose(HTTPResponses.badRequest(), on: self)
            }
            return
        }
        // body 阶段：流式喂解析器——超限在喂入途中即抛，先回 413 再断连（R-03）
        let slice = chunk.prefix(bodyRemaining)
        bodyRemaining -= slice.count
        if rawBody != nil {
            rawBody?.append(slice)
            if bodyRemaining == 0, let body = rawBody {
                engine?.handoffMCP(self, body: body)
            }
            return
        }
        do {
            try parser?.feed(Data(slice))
            if bodyRemaining > 0 {
                return
            }
            engine?.handoffToOrchestrator(self)
        } catch MultipartParseError.tooLarge {
            engine?.respondAndClose(HTTPResponses.tooLarge(), on: self)
        } catch {
            engine?.respondAndClose(HTTPResponses.badRequest(), on: self)
        }
    }
}

// MARK: - C4 实现主体（C-3：编排层，零业务）

/// 服务生命周期与请求编排：鉴权/路由/预算在引擎与本类之间分工，
/// 业务（识别/判重/抓取）全部单次转接 C2（BR3.7 零业务铁律）。
@MainActor
final class CaptureServer {
    /// 端口绑定重试上限（BR3.4「有限次」；degraded 注入按此值断言）。
    static let portRetryLimit = 3
    /// 单请求 5s 硬预算（BR3.6）。
    static let requestBudgetSeconds: TimeInterval = 5

    /// 配对区（SettingsView）的读面：当前运行目录承载 host:port 展示。
    /// 未运行/degraded 为 nil——配对不可用只是旁路状态，不构成错误（NFR5.2）。
    private(set) var runningDirectory: ChannelDirectory?

    private let submitter: any WikiCaptureSubmitting
    /// 主端点文件：写不进去 = 通道不可用（degraded）
    private let directoryStore: ChannelDirectoryStore
    /// 尽力镜像（分享扩展读的 App Group 容器）：写失败只留痕，不拖垮通道
    private let mirrorStores: [ChannelDirectoryStore]
    private let portProvider: () -> UInt16
    private let tokenProvider: () -> String
    private let logger: any CaptureLogging
    private let engine = CaptureServerEngine()

    /// 应用内 MCP 服务的入口（`Curator --mcp` 转发进来的 JSON-RPC 由它处理）。
    /// start 之前由应用装配；为 nil 时 /mcp 回 404。
    var mcpHandler: (@MainActor (String) async -> String?)?

    init(
        submitter: any WikiCaptureSubmitting,
        directoryStore: ChannelDirectoryStore,
        mirrorStores: [ChannelDirectoryStore] = [],
        // 默认绑固定端口（零配对通道）：扩展凭常量直连；注入 { 0 } 仍走系统随机
        portProvider: @escaping () -> UInt16 = { ChannelConstants.fixedPort },
        tokenProvider: @escaping () -> String = CaptureToken.generate,
        logger: any CaptureLogging = PulseCaptureLog()
    ) {
        self.submitter = submitter
        self.directoryStore = directoryStore
        self.mirrorStores = mirrorStores
        self.portProvider = portProvider
        self.tokenProvider = tokenProvider
        self.logger = logger
    }

    // MARK: 生命周期（W3）

    func start() -> CaptureServerStartResult {
        stop() // 幂等清场：旧监听与旧目录不许跨 start 存活（stale 复用即红灯）
        let token = tokenProvider()
        for _ in 0 ..< Self.portRetryLimit {
            guard let port = engine.bind(port: portProvider()) else { continue }
            let directory = ChannelDirectory(
                port: Int(port),
                token: token,
                pid: Int(ProcessInfo.processInfo.processIdentifier)
            )
            do {
                try directoryStore.write(directory)
            } catch {
                logger.recordFailure("通道目录写入", error: error)
                engine.shutdown()
                return .degraded(reason: "通道目录写入失败")
            }
            for mirror in mirrorStores {
                do {
                    try mirror.write(directory)
                } catch {
                    logger.recordFailure("通道目录镜像写入（分享扩展用）", error: error)
                }
            }
            engine.activate(
                token: token,
                onMCP: { [weak self] body, respond in
                    Task { @MainActor in
                        // 非 UTF-8 体按空串交给 MCP 服务，由它回 JSON-RPC Parse error
                        let line = String(bytes: body, encoding: .utf8) ?? ""
                        let reply = await self?.mcpHandler?(line)
                        respond(reply.map { Data($0.utf8) })
                    }
                },
                onCapture: { [weak self] parser, respond in
                    Task { @MainActor in
                        await self?.orchestrate(parser: parser, respond: respond)
                    }
                }
            )
            runningDirectory = directory
            return .running(directory)
        }
        logger.recordFailure(
            "通道端口绑定", error: CaptureError.internalFailure("重试 \(Self.portRetryLimit) 次耗尽")
        )
        return .degraded(reason: "端口绑定重试耗尽（\(Self.portRetryLimit) 次）")
    }

    func stop() {
        engine.shutdown()
        directoryStore.delete()
        mirrorStores.forEach { $0.delete() }
        runningDirectory = nil
    }

    // MARK: /capture 编排（W4 / BR3.7 / BR3.10）

    /// 收体完成后的处理链：定形（400）→ payload 构造 → 单次 C2 转接（5s 预算）→ 200/500。
    private func orchestrate(
        parser: MultipartParser, respond: @Sendable (Int, Data) -> Void
    ) async {
        let multipart: CaptureMultipart
        do {
            multipart = try parser.finish()
        } catch {
            respond(400, HTTPResponses.badRequestBody)
            return
        }
        // BR3.10 暂存键的消费点（u7 C2 增补落地，Q2=A）：扩展的 body/title/favicon
        // 自此进入 C2 载荷——u3 的暂存停靠站不变，编排只做一次显式搬运
        var payload = multipart.payload
        payload.imageBytes = multipart.imageBytes
        payload.body = multipart.body
        payload.title = multipart.title
        payload.favicon = multipart.favicon

        do {
            let outcome = try await submitWithBudget(payload)
            respond(200, Self.outcomeBody(outcome))
        } catch {
            // 500 同因两路：预算超期与 C2 异常——都留痕不吞错（BR3.6/C4 增补）
            logger.recordFailure("capture 请求处理", error: error)
            respond(500, HTTPResponses.serverErrorBody)
        }
    }

    /// 5s 硬预算竞速（nfr-design R-01 如实语义）：超期取消在途工作并回 500。
    /// 取消不保证赶在 upsert 之前——u2 把取消并入降级路径继续完成 upsert，
    /// 所以「客户端收 500 但条目已完整入库」是合法终态（无半写由 C1 原子性承载）；
    /// group 退出时等待被取消任务落定，正是为了让终态在响应前收敛。
    /// 一次性抬运箱：把「MainActor 隔离的 C2 转接」送进竞速子任务。
    /// @unchecked Sendable 的数据竞争证明：箱内两值只在 run() 里消费，
    /// 而 run() 是 @MainActor——子任务调用即 hop 回主隔离域串行执行，
    /// 创建点（MainActor）到消费点（MainActor）之间无并发访问。
    /// 直接在子闭包里写 box.submitter.submit(...) 会被区域检查器拒绝：
    /// 非隔离上下文取非 Sendable 成员即「退出隔离域」，方法化的 hop 是正路。
    private struct TransferBox: @unchecked Sendable {
        let submitter: any WikiCaptureSubmitting
        let payload: CapturePayload

        @MainActor
        func run() async throws -> WikiCaptureOutcome? {
            try await submitter.submit(payload)
        }
    }

    private func submitWithBudget(_ payload: CapturePayload) async throws -> WikiCaptureOutcome {
        let box = TransferBox(submitter: submitter, payload: payload)
        return try await withThrowingTaskGroup(of: WikiCaptureOutcome?.self) { group in
            group.addTask {
                try await box.run()
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(Self.requestBudgetSeconds))
                return nil
            }
            // 双层可选：外层 nil=无孩子完成（不可能，两条臂都必返回），
            // 内层 nil=计时臂先到=预算超期
            let firstFinished = try await group.next() ?? nil
            group.cancelAll()
            guard let winner = firstFinished else {
                throw CaptureError.internalFailure("5s 预算超期")
            }
            return winner
        }
    }

    /// 200 wire 体：{outcome, item}（C4 冻结形状；item 为消费面所需的最小字段集）。
    private static func outcomeBody(_ outcome: WikiCaptureOutcome) -> Data {
        let outcomeName: String
        let item: WikiItem
        switch outcome {
        case let .created(created, _):
            outcomeName = "created"
            item = created
        case let .existing(existing):
            outcomeName = "existing"
            item = existing
        }
        let itemObject: [String: Any] = [
            "canonicalKey": item.canonicalKey,
            "type": item.type.rawValue,
            "title": item.title,
            "url": item.url ?? "",
        ]
        let body: [String: Any] = ["outcome": outcomeName, "item": itemObject]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }
}
