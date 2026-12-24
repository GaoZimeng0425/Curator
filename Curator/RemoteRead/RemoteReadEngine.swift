import Darwin
import Foundation
import Network

// 谁能连进来（Tailscale / 飞连两种网）、这台 Mac 在当前网上的地址，都在 RemoteReadNetwork.swift；
// 这里只管帧与准入的执行：连接一建立就按来源地址问准入，之后才读请求头。

// MARK: - wire 响应（Content-Length-only 小帧面，沿用 CaptureServer 已验证帧模式）

nonisolated enum RemoteReadResponses {
    /// 401 同构响应（NFR1）：token 缺失与错误走同一构造——字节级一致，防探测。
    static let unauthorizedBody = Data(#"{"error":"unauthorized"}"#.utf8)
    static let notFoundBody = Data(#"{"error":"not-found"}"#.utf8)
    static let serverErrorBody = Data(#"{"error":"server-error"}"#.utf8)
    static let badRequestBody = Data(#"{"error":"bad-request"}"#.utf8)
    static let tooLargeBody = Data(#"{"error":"payload-too-large"}"#.utf8)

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

    static func notFound() -> Data {
        make(status: 404, reason: "Not Found", contentType: "application/json", body: notFoundBody)
    }

    static func serverError() -> Data {
        make(status: 500, reason: "Internal Server Error", contentType: "application/json", body: serverErrorBody)
    }

    static func badRequest() -> Data {
        make(status: 400, reason: "Bad Request", contentType: "application/json", body: badRequestBody)
    }

    /// 400，带一句原因（请求格式不合法：哪个参数重复了）。原因经 JSON 编码——参数名来自请求，不能直接拼进响应体
    static func badRequest(describing error: RemoteReadRouter.RequestFormatError) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: ["error": "bad-request", "detail": error.detail])) ?? badRequestBody
        return make(status: 400, reason: "Bad Request", contentType: "application/json", body: body)
    }

    static let forbiddenNetworkBody = Data(#"{"error":"forbidden-network"}"#.utf8)

    /// 403：来源不在当前连接方式信任的网段里。那句话随连接方式走，同样经 JSON 编码进响应体
    static func forbiddenNetwork(_ message: String) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: ["error": "forbidden-network", "message": message]))
            ?? forbiddenNetworkBody
        return make(status: 403, reason: "Forbidden", contentType: "application/json", body: body)
    }

    static func tooLarge() -> Data {
        make(status: 413, reason: "Payload Too Large", contentType: "application/json", body: tooLargeBody)
    }

    /// 写面 capture 的错误响应（FR2.2/FR1.3）：错误体借回环 /capture 的同形字节
    /// （bad-payload / payload-too-large——协议复用），帧构造用本面的 make。
    static func captureBadRequest() -> Data {
        make(status: 400, reason: "Bad Request", contentType: "application/json",
             body: HTTPResponses.badRequestBody)
    }

    static func captureTooLarge() -> Data {
        make(status: 413, reason: "Payload Too Large", contentType: "application/json",
             body: HTTPResponses.tooLargeBody)
    }

    static func json(_ body: Data) -> Data {
        make(status: 200, reason: "OK", contentType: "application/json", body: body)
    }

    static func image(contentType: String, body: Data) -> Data {
        make(status: 200, reason: "OK", contentType: contentType, body: body)
    }
}

// MARK: - 引擎（NWListener + 连接处理，队列封闭状态；GET 即答 + 两写路由收体）

/// 路由命中后移交编排层的形状：已解析的路由值 + 回写闭包。
/// respond(status, contentType, body) 线程安全（内部落回引擎队列）。
typealias RemoteReadHandler =
    @Sendable (RemoteReadRouter.Route, @escaping @Sendable (Int, String, Data) -> Void) -> Void

/// POST /api/v1/capture 收体完成后移交编排层（FR2.2）：已喂完体的解析器
/// （finish 归 MainActor）+ 回写闭包——与回环 CaptureHandler 同形。
typealias RemoteWriteCaptureHandler =
    @Sendable (MultipartParser, @escaping @Sendable (Int, String, Data) -> Void) -> Void

/// POST /api/v1/move 收体完成后移交编排层（FR2.2）：JSON 体原文 + 回写闭包。
typealias RemoteWriteMoveHandler =
    @Sendable (Data, @escaping @Sendable (Int, String, Data) -> Void) -> Void

/// 网络面引擎：与 CaptureServerEngine 同构的队列封闭约定（@unchecked Sendable 的
/// 唯一理由）。GET 即答（head 收完即路由）；仅两个写路由按 Content-Length 收体
/// （FR2.2）——手写 HTTP/1.1 帧改动集中在收体一路，帧约定（Content-Length-only、
/// 先回再断、头 16KB 上限）与 CaptureServer 完全同法。
final nonisolated class RemoteReadEngine: @unchecked Sendable {
    /// 请求头大小上限：超限即坏流，快速失败（与 CaptureServer 同口径）
    static let headLimitBytes = 16 * 1024
    /// 写路由 capture 收体闸门（FR1.3 限额沿用）：与回环 /capture 同公式——
    /// image 10MB + payload 1MB + 帧开销；超限头部即判 413，体一字节不读（R-03 同法）
    static let captureBodyLimitBytes =
        MultipartParser.imageByteLimit + MultipartParser.payloadByteLimit + 4096
    /// 写路由 move 的 JSON 体上限：{id,destDir} 是小 JSON，按 payload 文本部件
    /// 同限（1MB）防滥用；超限同样先回 413 再断连。
    static let moveBodyLimitBytes = MultipartParser.payloadByteLimit

    let queue = DispatchQueue(label: "dev.curator.remote-read-server")
    private var listener: NWListener?
    private var connections: [RemoteReadConnection] = []
    private(set) var boundPort: UInt16?
    private var token = ""
    /// 此刻的准入（连接方式选中的那种网）：连接一建立就问它。与 token 一样由 activate 换入
    private var admission: (@Sendable () -> any RemoteReadAdmission)?
    private var handler: RemoteReadHandler?
    private var onCapture: RemoteWriteCaptureHandler?
    private var onMove: RemoteWriteMoveHandler?

    /// 绑定指定 host:port（0=系统随机），阻塞至 ready/failed；失败返回 nil 由上层重试。
    /// host 为 nil = 监听全部网卡，谁能连进来由准入按来源地址判（remotesync 的做法：地址会变的网——
    /// 飞连每次重连换地址——监听才不用跟着重绑）；测试注入 127.0.0.1 只绑回环保持封闭。
    func bind(host: String?, port: UInt16) -> UInt16? {
        let parameters = NWParameters.tcp
        let endpointPort: NWEndpoint.Port = port == 0 ? .any : NWEndpoint.Port(rawValue: port) ?? .any
        let listener: NWListener?
        if let host {
            parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: endpointPort)
            listener = try? NWListener(using: parameters)
        } else {
            listener = try? NWListener(using: parameters, on: endpointPort)
        }
        guard let listener else { return nil }

        let semaphore = DispatchSemaphore(value: 0)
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
            self?.queue.async { self?.accept(connection) }
        }
        listener.start(queue: queue)

        guard semaphore.wait(timeout: .now() + 2) == .success, let bound = box.value else {
            listener.cancel()
            return nil
        }
        queue.sync {
            self.listener = listener
            self.boundPort = bound
        }
        return bound
    }

    /// 准入、token 与编排回调就位（bind 成功后由 RemoteReadServer 调用）。
    /// admission 现读连接方式：换了连接方式，已经在听的连接立刻按新的判，不用重启。
    /// onCapture/onMove 是手机写面的两个收体回调（FR2.2）；缺省 nil = 只读面
    /// （现役只读语义零变化）。
    func activate(
        token: String,
        admission: @escaping @Sendable () -> any RemoteReadAdmission,
        handler: @escaping RemoteReadHandler,
        onCapture: RemoteWriteCaptureHandler? = nil,
        onMove: RemoteWriteMoveHandler? = nil
    ) {
        queue.sync {
            self.token = token
            self.admission = admission
            self.handler = handler
            self.onCapture = onCapture
            self.onMove = onMove
        }
    }

    /// token 再生成即吊销（FR1.4）：运行中换入新值，旧 token 的下一次请求即 401。
    /// 读写两端共用同一 token——一次吊销同时断手机浏览与手机写（FR2.3）。
    func updateToken(_ token: String) {
        queue.sync {
            self.token = token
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
            admission = nil
            handler = nil
            onCapture = nil
            onMove = nil
        }
    }

    // MARK: 连接与准入（全部在 queue 上执行）

    private func accept(_ socket: NWConnection) {
        let connection = RemoteReadConnection(socket: socket, engine: self)
        connections.append(connection)
        connection.start()
    }

    func remove(_ connection: RemoteReadConnection) {
        connection.socket.cancel()
        connections.removeAll { $0 === connection }
    }

    /// 来源准入：连接一建立、读任何字节之前就问当前连接方式下的网。读不到来源地址一律不放行
    func admits(_ connection: RemoteReadConnection) -> Bool {
        guard let admission, let host = Self.remoteAddress(of: connection.socket) else { return false }
        return admission().admits(host)
    }

    /// 不放行的来源：回 403 带这种网的那句话，就断——请求一个字节都不读
    func rejectForNetwork(_ connection: RemoteReadConnection) {
        let message = admission?().rejectionMessage ?? "连接被拒绝"
        respondAndClose(RemoteReadResponses.forbiddenNetwork(message), on: connection)
    }

    /// 连接另一端的数字地址：监听全部网卡后，谁能进来只能看来源。域名与解析不了的回 nil
    static func remoteAddress(of socket: NWConnection) -> String? {
        if let host = text(socket.endpoint) { return host }
        guard let path = socket.currentPath, let remote = path.remoteEndpoint else { return nil }
        return text(remote)
    }

    private static func text(_ endpoint: NWEndpoint) -> String? {
        guard case let .hostPort(host, _) = endpoint else { return nil }
        return text(host)
    }

    private static func text(_ host: NWEndpoint.Host) -> String? {
        switch host {
        case let .ipv4(address): address.debugDescription
        case let .ipv6(address): address.debugDescription
        default: nil
        }
    }

    /// token 准入：恒定时间比较（NFR1），缺失与错误同判 false。
    func authorized(_ requestToken: String?) -> Bool {
        guard !token.isEmpty, let requestToken else { return false }
        return TokenComparison.constantTimeEquals(token, requestToken)
    }

    /// 写路由通道头校验（FR2.2）：与回环 /capture 同一结构性门槛 `X-Curator: 1`
    /// （非秘密——网页 form 发不出自定义头，fetch 自定义头必先 CORS 预检而本服务端
    /// 不回预检）。拒绝字节与 token 失败同一份 401（写面四类拒绝同构惯例，防探测）。
    func hasChannelHeader(_ headers: [String: String]) -> Bool {
        headers["x-curator"] == "1"
    }

    /// head 收完即分派：准入先于路由与错误细分（与 CaptureServer 同口径）——
    /// 401/404 不泄露端点存在性差异；GET 命中移交 MainActor 编排层，
    /// 两写路由进入收体阶段（FR2.2）。
    func handleHead(_ head: String, bodyPrefix: Data, connection: RemoteReadConnection) {
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.first?.components(separatedBy: " ") ?? []
        guard requestLine.count >= 2 else {
            return respondAndClose(RemoteReadResponses.badRequest(), on: connection)
        }
        let method = requestLine[0]
        let target = requestLine[1]

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }

        // 准入先于路由：token 缺失/错误同一份 401 字节（NFR1 防探测）
        guard authorized(headers["x-curator-token"]) else {
            return respondAndClose(RemoteReadResponses.unauthorized(), on: connection)
        }

        let route: RemoteReadRouter.Route?
        do {
            route = try RemoteReadRouter.route(method: method, rawTarget: target)
        } catch let error as RemoteReadRouter.RequestFormatError {
            // 请求格式不合法：400 并说明原因（此前重复参数会让整个进程崩溃）
            return respondAndClose(RemoteReadResponses.badRequest(describing: error), on: connection)
        } catch {
            return respondAndClose(RemoteReadResponses.badRequest(), on: connection)
        }

        // 写路由（FR2.2）：token 之上再要通道头；缺失与错 token 同一份 401 字节。
        // 收体闸门（Content-Length/Content-Type/限额）在此判定——先回 413 再断连。
        if let writeRoute = route, writeRoute == .capture || writeRoute == .move {
            guard hasChannelHeader(headers) else {
                return respondAndClose(RemoteReadResponses.unauthorized(), on: connection)
            }
            return beginWriteBody(
                route: writeRoute, headers: headers, bodyPrefix: bodyPrefix, connection: connection
            )
        }

        guard let route, let handler else {
            return respondAndClose(RemoteReadResponses.notFound(), on: connection)
        }
        handler(route) { [weak self] status, contentType, body in
            // 编排层可能在 MainActor 调 respond——回写必须落回引擎队列
            self?.queue.async {
                let response = Self.wireResponse(status: status, contentType: contentType, body: body)
                self?.respondAndClose(response, on: connection)
            }
        }
    }

    // MARK: 写路由收体（FR2.2：仅 capture/move 按 Content-Length 读体）

    private func beginWriteBody(
        route: RemoteReadRouter.Route,
        headers: [String: String],
        bodyPrefix: Data,
        connection: RemoteReadConnection
    ) {
        guard let contentLength = Int(headers["content-length"] ?? ""), contentLength >= 0 else {
            return respondAndClose(RemoteReadResponses.badRequest(), on: connection)
        }
        switch route {
        case .capture:
            // 形状校验与回环 beginCaptureBody 同法：multipart + Content-Length 缺一即 400
            // （错误体与回环 /capture 同形 bad-payload）
            guard let contentType = headers["content-type"],
                  contentType.lowercased().contains("multipart/form-data")
            else {
                return respondAndClose(RemoteReadResponses.captureBadRequest(), on: connection)
            }
            guard contentLength <= Self.captureBodyLimitBytes else {
                // 头部即可判超限：体一字节不读，先回 413 再断连（R-03）
                return respondAndClose(RemoteReadResponses.captureTooLarge(), on: connection)
            }
            connection.beginBody(
                contentLength: contentLength,
                parser: MultipartParser(contentType: contentType),
                prefix: bodyPrefix
            )
        case .move:
            // 空体必不是合法 {id,destDir}——按 bad-request 拒
            guard contentLength > 0 else {
                return respondAndClose(RemoteReadResponses.badRequest(), on: connection)
            }
            guard contentLength <= Self.moveBodyLimitBytes else {
                return respondAndClose(RemoteReadResponses.tooLarge(), on: connection)
            }
            connection.beginRawBody(contentLength: contentLength, prefix: bodyPrefix)
        default:
            respondAndClose(RemoteReadResponses.notFound(), on: connection)
        }
    }

    /// capture 收体完成 → 移交共享收录管线（MainActor）；引擎不再读这条连接。
    func handoffCapture(_ connection: RemoteReadConnection) {
        guard let parser = connection.parser else { return }
        let handler = onCapture
        queue.async { [weak self] in
            guard let self, let handler else {
                self?.remove(connection)
                return
            }
            handler(parser) { [weak self] status, contentType, body in
                // 编排层在 MainActor 调 respond——回写必须落回引擎队列
                self?.queue.async {
                    let response = Self.wireResponse(status: status, contentType: contentType, body: body)
                    self?.respondAndClose(response, on: connection)
                }
            }
        }
    }

    /// move 收体完成 → 移交编排层（MainActor）。
    func handoffMove(_ connection: RemoteReadConnection, body: Data) {
        let handler = onMove
        queue.async { [weak self] in
            guard let self, let handler else {
                self?.remove(connection)
                return
            }
            handler(body) { [weak self] status, contentType, body in
                self?.queue.async {
                    let response = Self.wireResponse(status: status, contentType: contentType, body: body)
                    self?.respondAndClose(response, on: connection)
                }
            }
        }
    }

    private static func wireResponse(status: Int, contentType: String, body: Data) -> Data {
        let reason = switch status {
        case 200: "OK"
        case 400: "Bad Request"
        case 401: "Unauthorized"
        case 403: "Forbidden"
        case 404: "Not Found"
        default: "Internal Server Error"
        }
        return RemoteReadResponses.make(status: status, reason: reason, contentType: contentType, body: body)
    }

    /// 写完整响应后才 cancel——「先回再断」的定序保证（与 CaptureServer 同法）。
    func respondAndClose(_ response: Data, on connection: RemoteReadConnection) {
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

// MARK: - 单连接（GET 即答；写路由 head → body 两阶段，与 CaptureServer.Connection 同法）

final nonisolated class RemoteReadConnection: @unchecked Sendable {
    let socket: NWConnection
    /// 响应已定（写回中或已写回）：此后不再读也不再喂——单请求单响应的终结位。
    var finished = false
    private weak var engine: RemoteReadEngine?
    private var headBuffer = Data()
    private var bodyRemaining = 0
    private(set) var parser: MultipartParser?
    /// /api/v1/move 的原样收体缓冲（JSON 文本，不走 multipart 解析）
    private var rawBody: Data?

    /// 是否已过头部进入收体阶段（multipart 或原样体）——仅两写路由会置位
    private var inBodyPhase: Bool {
        parser != nil || rawBody != nil
    }

    init(socket: NWConnection, engine: RemoteReadEngine) {
        self.socket = socket
        self.engine = engine
    }

    func start() {
        guard let engine else { return }
        socket.stateUpdateHandler = { [weak self, weak engine] state in
            guard let self, let engine else { return }
            switch state {
            case .ready:
                // 来源准入在读任何字节之前：不在当前连接方式信任的网段里，回 403 就断
                guard engine.admits(self) else {
                    return engine.rejectForNetwork(self)
                }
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

    private func receiveNext() {
        socket.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self, let engine, !finished else { return }
            if let data, !data.isEmpty {
                consume(data)
                // consume 内可能已回响应（401/404/413）或已移交编排——都不再续读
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

    /// GET 即答；写路由读到 \r\n\r\n 交引擎分派（保留 bodyPrefix 供收体）；
    /// 收体阶段流式喂解析器或累计原样体（与 CaptureServer.Connection 同法）。
    private func consume(_ chunk: Data) {
        if !inBodyPhase {
            headBuffer.append(chunk)
            if let range = headBuffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(data: headBuffer[..<range.lowerBound], encoding: .utf8) ?? ""
                let prefix = Data(headBuffer[range.upperBound...])
                headBuffer.removeAll()
                engine?.handleHead(head, bodyPrefix: prefix, connection: self)
            } else if headBuffer.count > RemoteReadEngine.headLimitBytes {
                engine?.respondAndClose(RemoteReadResponses.badRequest(), on: self)
            }
            return
        }
        // body 阶段：流式喂解析器——超限在喂入途中即抛，先回 413 再断连（R-03）
        let slice = chunk.prefix(bodyRemaining)
        bodyRemaining -= slice.count
        if rawBody != nil {
            rawBody?.append(slice)
            if bodyRemaining == 0, let body = rawBody {
                engine?.handoffMove(self, body: body)
            }
            return
        }
        do {
            try parser?.feed(Data(slice))
            if bodyRemaining > 0 {
                return
            }
            engine?.handoffCapture(self)
        } catch MultipartParseError.tooLarge {
            // 错误体与回环 /capture 同形（payload-too-large / bad-payload）
            engine?.respondAndClose(RemoteReadResponses.captureTooLarge(), on: self)
        } catch {
            engine?.respondAndClose(RemoteReadResponses.captureBadRequest(), on: self)
        }
    }
}
