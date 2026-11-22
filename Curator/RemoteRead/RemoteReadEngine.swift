import Darwin
import Foundation
import Network

// MARK: - Tailscale 接口发现（FR1.1/NFR1：只监听 tailnet，不绑公网/局域网广播地址）

nonisolated enum TailnetInterface {
    /// 100.64.0.0/10（CGNAT 段，Tailscale 地址专属）：100.64.0.0 – 100.127.255.255。
    /// 纯函数：形状判断与 getifaddrs 枚举解耦，单测直接喂地址串（FR1.1）。
    static func isTailnetIPv4(_ address: String) -> Bool {
        var addr = in_addr()
        guard inet_pton(AF_INET, address, &addr) == 1 else { return false }
        // inet_pton 写入的 4 字节即网络序地址——按内存字节取前两段，跨端安全
        let bytes = withUnsafeBytes(of: addr.s_addr) { Array($0) }
        return bytes[0] == 100 && (64 ... 127).contains(bytes[1])
    }

    /// 枚举本机所有 IPv4 接口地址里的 tailnet 地址；空 = 未检测到 Tailscale
    /// （FR1.1：服务不启动，设置页提示）。
    static func tailnetIPv4Addresses() -> [String] {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }

        var results: [String] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let interface = current.pointee
            defer { cursor = interface.ifa_next }
            guard let sockaddrPtr = interface.ifa_addr, sockaddrPtr.pointee.sa_family == UInt8(AF_INET) else {
                continue
            }
            var addr = sockaddr_in()
            memcpy(&addr, sockaddrPtr, min(Int(sockaddrPtr.pointee.sa_len), MemoryLayout<sockaddr_in>.size))
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &addr.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                continue
            }
            let address = String(cString: buffer)
            if isTailnetIPv4(address) {
                results.append(address)
            }
        }
        return results
    }
}

// MARK: - wire 响应（Content-Length-only 小帧面，沿用 CaptureServer 已验证帧模式）

nonisolated enum RemoteReadResponses {
    /// 401 同构响应（NFR1）：token 缺失与错误走同一构造——字节级一致，防探测。
    static let unauthorizedBody = Data(#"{"error":"unauthorized"}"#.utf8)
    static let notFoundBody = Data(#"{"error":"not-found"}"#.utf8)
    static let serverErrorBody = Data(#"{"error":"server-error"}"#.utf8)
    static let badRequestBody = Data(#"{"error":"bad-request"}"#.utf8)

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

    static func json(_ body: Data) -> Data {
        make(status: 200, reason: "OK", contentType: "application/json", body: body)
    }

    static func image(contentType: String, body: Data) -> Data {
        make(status: 200, reason: "OK", contentType: contentType, body: body)
    }
}

// MARK: - 引擎（NWListener + GET-only 连接处理，队列封闭状态）

/// 路由命中后移交编排层的形状：已解析的路由值 + 回写闭包。
/// respond(status, contentType, body) 线程安全（内部落回引擎队列）。
typealias RemoteReadHandler =
    @Sendable (RemoteReadRouter.Route, @escaping @Sendable (Int, String, Data) -> Void) -> Void

/// 网络面引擎：与 CaptureServerEngine 同构的队列封闭约定（@unchecked Sendable 的
/// 唯一理由），但只收 GET（无请求体）：head 收完即路由响应——面更小，攻击面也更小。
final nonisolated class RemoteReadEngine: @unchecked Sendable {
    /// 请求头大小上限：超限即坏流，快速失败（与 CaptureServer 同口径）
    static let headLimitBytes = 16 * 1024

    let queue = DispatchQueue(label: "dev.curator.remote-read-server")
    private var listener: NWListener?
    private var connections: [RemoteReadConnection] = []
    private(set) var boundPort: UInt16?
    private var token = ""
    private var handler: RemoteReadHandler?

    /// 绑定指定 host:port（0=系统随机），阻塞至 ready/failed；失败返回 nil 由上层重试。
    /// 生产 host = tailnet 地址（NFR1：requiredLocalEndpoint 在内核层排除其它网卡）；
    /// 测试注入 127.0.0.1 绑回环保持封闭。
    func bind(host: String, port: UInt16) -> UInt16? {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(host),
            port: port == 0 ? .any : NWEndpoint.Port(rawValue: port) ?? .any
        )
        guard let listener = try? NWListener(using: parameters) else { return nil }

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

    /// token 与编排回调就位（bind 成功后由 RemoteReadServer 调用）。
    func activate(token: String, handler: @escaping RemoteReadHandler) {
        queue.sync {
            self.token = token
            self.handler = handler
        }
    }

    /// token 再生成即吊销（FR1.4）：运行中换入新值，旧 token 的下一次请求即 401。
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
            handler = nil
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

    /// token 准入：恒定时间比较（NFR1），缺失与错误同判 false。
    func authorized(_ requestToken: String?) -> Bool {
        guard !token.isEmpty, let requestToken else { return false }
        return TokenComparison.constantTimeEquals(token, requestToken)
    }

    /// head 收完即路由：准入先于路由与错误细分（与 CaptureServer 同口径）——
    /// 401/404 不泄露端点存在性差异；命中才移交 MainActor 编排层。
    func handleHead(_ head: String, connection: RemoteReadConnection) {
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

        guard let route = RemoteReadRouter.route(method: method, rawTarget: target), let handler else {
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

    private static func wireResponse(status: Int, contentType: String, body: Data) -> Data {
        let reason = switch status {
        case 200: "OK"
        case 400: "Bad Request"
        case 401: "Unauthorized"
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

// MARK: - 单连接（GET-only：head 收完即终）

final nonisolated class RemoteReadConnection: @unchecked Sendable {
    let socket: NWConnection
    /// 响应已定（写回中或已写回）：此后不再读——单请求单响应的终结位。
    var finished = false
    private weak var engine: RemoteReadEngine?
    private var headBuffer = Data()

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
                receiveNext()
            case .failed, .cancelled:
                engine.remove(self)
            default:
                break
            }
        }
        socket.start(queue: engine.queue)
    }

    private func receiveNext() {
        socket.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self, let engine, !finished else { return }
            if let data, !data.isEmpty {
                consume(data)
                guard !finished, error == nil else {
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

    /// GET-only：读到 \r\n\r\n 即交引擎路由；超限头快速失败。
    private func consume(_ chunk: Data) {
        headBuffer.append(chunk)
        if let range = headBuffer.range(of: Data("\r\n\r\n".utf8)) {
            let head = String(data: headBuffer[..<range.lowerBound], encoding: .utf8) ?? ""
            headBuffer.removeAll()
            engine?.handleHead(head, connection: self)
        } else if headBuffer.count > RemoteReadEngine.headLimitBytes {
            engine?.respondAndClose(RemoteReadResponses.badRequest(), on: self)
        }
    }
}
