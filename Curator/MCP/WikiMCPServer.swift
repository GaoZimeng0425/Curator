import Foundation

// MARK: - MCP server（stdio · JSON-RPC 2.0 · 双代际）

//
// 现代代际（2026-07-28 起）：每请求在 params._meta 里带 protocolVersion +
// clientCapabilities，server/discover 必实现；结果带 resultType: "complete"；
// 列表类结果（tools/list）另须带缓存提示 ttlMs + cacheScope，缺则对端整表拒收。
// 旧代际（2025-11-25 及以前，initialize 握手）：不带 _meta 的请求一律按旧代际服务。
// 判定规则：initialize → 旧代际；params._meta 存在 → 现代代际（严格校验）；否则 → 旧代际。
// stdin 每行一条消息；id 原样回显；通知不回。全部响应一行 JSON。
//
// 进程模型（2026-11-14）：MCP 只在 Curator 应用运行时可用，读写全部由应用处理。
// - 应用内：本类以 init(library:capture:) 挂在本地通道 POST /mcp 上，与界面共用同一个 WikiLibrary——
//   MCP 与界面是同一条写入路径，写完界面即刻可见，不需要任何文件监听或轮询；
// - `Curator --mcp`（客户端经 stdio 拉起的独立进程）：只做转发（WikiMCPForwarder），
//   应用未运行时由本类的「不可用」实例应答握手，工具调用如实回报「Curator 未运行」，绝不自己读写文件。

@MainActor
final class WikiMCPServer {
    static let protocolVersionModern = "2026-07-28"
    static let protocolVersionLegacy = "2025-11-25"
    static let supportedVersions = [protocolVersionModern, protocolVersionLegacy]
    static let serverName = "curator"
    static let serverVersion = "0.1.0"

    /// nil = 转发端的「不可用」实例：不持有资料库，工具调用一律回报 unavailableReason
    private let library: WikiLibrary?
    private let capture: WikiCaptureService?
    private let unavailableReason: String?

    static let appNotRunningMessage =
        "Curator 未运行：MCP 的读写都由 Curator 应用处理，请先打开 Curator 再重试。"

    /// 应用内：与界面共用同一个 library——MCP 与界面走同一条写入路径
    init(library: WikiLibrary, capture: WikiCaptureService) {
        self.library = library
        self.capture = capture
        unavailableReason = nil
    }

    /// 独立实例（测试用）：自建 library 并读一次盘
    convenience init(root: URL, fetcher: any MetadataFetching) {
        let library = WikiLibrary(root: root)
        library.refresh()
        self.init(
            library: library,
            capture: WikiCaptureService(library: library, fetcher: fetcher, defaultSource: .manual)
        )
    }

    /// 转发端兜底：应用未运行时应答握手与工具清单，工具调用如实报不可用
    private init(unavailableReason: String) {
        library = nil
        capture = nil
        self.unavailableReason = unavailableReason
    }

    /// `--mcp` 入口：主线程不建 UI，空转 RunLoop；stdin 循环在后台线程，
    /// 每行先转发给运行中的应用；应用不在时交本地「不可用」实例应答。stdin EOF 才退出。
    static func runAndExit() -> Never {
        let fallback = WikiMCPServer(unavailableReason: appNotRunningMessage)
        DispatchQueue.global(qos: .userInitiated).async {
            fallback.stdinLoop()
        }
        RunLoop.main.run()
        fatalError("RunLoop 不应退出")
    }

    // MARK: stdin 循环（后台线程，逐行阻塞读取）

    private nonisolated func stdinLoop() {
        while let line = readLine(strippingNewline: true) {
            guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            switch WikiMCPForwarder.forward(line) {
            case let .reply(out):
                if let out {
                    writeLine(out)
                }
            case .appUnavailable:
                if let out = dispatchToMain(line) {
                    writeLine(out)
                }
            }
        }
        exit(0) // stdin 关闭（agent 会话结束）→ 进程退出
    }

    private nonisolated func dispatchToMain(_ line: String) -> String? {
        let semaphore = DispatchSemaphore(value: 0)
        let box = LineResultBox()
        DispatchQueue.main.async {
            Task { @MainActor [weak self] in
                box.value = await self?.handleLine(line)
                semaphore.signal()
            }
        }
        semaphore.wait()
        return box.value
    }

    private nonisolated func writeLine(_ json: String) {
        FileHandle.standardOutput.write(Data((json + "\n").utf8))
    }

    // MARK: 消息处理（主线程；单测直接调用）

    @MainActor
    func handleLine(_ line: String) async -> String? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return errorResponse(id: nil, code: -32700, message: "Parse error")
        }
        let id = object["id"]
        guard let method = object["method"] as? String else {
            return id == nil ? nil : errorResponse(id: id, code: -32600, message: "Invalid Request: 缺少 method")
        }
        let params = object["params"] as? [String: Any]

        // 通知（无 id）：不回任何内容；目前没有需要落地的通知
        if id == nil {
            return nil
        }

        // 代际判定的唯一信号 = _meta 里的 protocolVersion：
        // OpenCode/Claude Code 等旧代际客户端会在 _meta 放 sessionID，但不放 version——
        // 缺 version 即旧代际，按旧代际服务（不报 32602）。
        let modernMeta = (params?["_meta"] as? [String: Any])
        let hasModernVersion = modernMeta?[Self.metaKey("protocolVersion")] != nil
        let isModern = hasModernVersion || method == "server/discover"

        if isModern, let failure = validateModernMeta(modernMeta, method: method) {
            return errorResponse(id: id, code: failure.code, message: failure.message, data: failure.data)
        }

        switch method {
        case "initialize":
            return initializeResponse(id: id, params: params)
        case "server/discover":
            return discoverResponse(id: id)
        case "ping":
            return successResponse(id: id, result: isModern ? ["resultType": "complete"] : [:])
        case "tools/list":
            return toolsListResponse(id: id, modern: isModern)
        case "tools/call":
            return await toolsCall(id: id, params: params, modern: isModern)
        case "notifications/initialized", "notifications/cancelled":
            return nil // 通知不回
        default:
            return errorResponse(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: 现代代际校验

    private struct MetaFailure {
        var code: Int
        var message: String
        var data: [String: Any]?
    }

    /// modern 请求必须带 _meta（protocolVersion + clientCapabilities）；
    /// server/discover 按规范也带，但宽容缺失——按现代代际处理即可。
    private func validateModernMeta(_ meta: [String: Any]?, method: String) -> MetaFailure? {
        // server/discover 允许零 _meta 探测；其余 modern 请求进入此函数时版本必存在
        guard let meta, let version = meta[Self.metaKey("protocolVersion")] as? String else {
            return method == "server/discover"
                ? nil
                : MetaFailure(code: -32602, message: "Invalid params: _meta 缺少 io.modelcontextprotocol/protocolVersion", data: nil)
        }
        guard Self.supportedVersions.contains(version) else {
            return MetaFailure(
                code: -32022,
                message: "Unsupported protocol version",
                data: ["supported": Self.supportedVersions, "requested": version]
            )
        }
        guard meta[Self.metaKey("clientCapabilities")] is [String: Any] else {
            return MetaFailure(code: -32602, message: "Invalid params: _meta 缺少 io.modelcontextprotocol/clientCapabilities（object）", data: nil)
        }
        return nil
    }

    private static func metaKey(_ name: String) -> String {
        "io.modelcontextprotocol/\(name)"
    }

    // MARK: 各方法实现

    private var serverInfoMeta: [String: Any] {
        [Self.metaKey("serverInfo"): ["name": Self.serverName, "version": Self.serverVersion]]
    }

    private func initializeResponse(id: Any?, params: [String: Any]?) -> String {
        // 旧代际握手：回客户端请求的版本（若支持），否则回我们支持的旧版本
        let requested = (params?["protocolVersion"] as? String)
        let negotiated = requested.flatMap { Self.supportedVersions.contains($0) ? $0 : nil }
            ?? Self.protocolVersionLegacy
        return successResponse(id: id, result: [
            "protocolVersion": negotiated,
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": ["name": Self.serverName, "version": Self.serverVersion],
        ])
    }

    private func discoverResponse(id: Any?) -> String {
        successResponse(id: id, result: [
            "resultType": "complete",
            "supportedVersions": Self.supportedVersions,
            "capabilities": ["tools": [:]],
            "_meta": serverInfoMeta,
            "instructions": "Curator = 个人藏品库（markdown 文件树）。整理流程：先 list_inbox 看待整理，search/get 读条目，move 归位到目录；"
                + "create 收录新条目；找某一个有名字的东西直接 search，查一个主题先 wiki_list、再 tree / tree(dir)、最后 search；delete 会进废纸篓。"
                + "同步进「待整理」的条目：list_inbox 翻页读，move_many 批量归位。"
                + "Wiki 层：用户问「帮我查一下 X」时先 wiki_list / wiki_read 看有没有现成的主题页，没有就读条目后 wiki_write 写成一页；条目写 [[8 位 id]]，页互链写 [[wiki:slug]]，巡检与盲区调 wiki_audit。",
            "cacheScope": "public",
            "ttlMs": 3_600_000,
        ])
    }

    /// 现代代际的 tools/list 必带缓存提示：缺 ttlMs / cacheScope 时 ZCode 判
    /// `Invalid result for tools/list` 整表拒收（2026-11-06 线上实况）。
    /// 工具表随构建固定、不因调用方而异，与 discover 同取 public / 1h。
    private func toolsListResponse(id: Any?, modern: Bool) -> String {
        guard modern else {
            return successResponse(id: id, result: ["tools": WikiMCPToolDefinitions.definitions])
        }
        return successResponse(id: id, result: [
            "resultType": "complete",
            "tools": WikiMCPToolDefinitions.definitions,
            "_meta": serverInfoMeta,
            "cacheScope": "public",
            "ttlMs": 3_600_000,
        ])
    }

    @MainActor
    private func toolsCall(id: Any?, params: [String: Any]?, modern: Bool) async -> String {
        guard let name = params?["name"] as? String else {
            return errorResponse(id: id, code: -32602, message: "Invalid params: 缺少 name")
        }
        guard WikiMCPToolDefinitions.definitions.contains(where: { $0["name"] as? String == name }) else {
            return errorResponse(id: id, code: -32602, message: "Unknown tool: \(name)")
        }
        let arguments = (params?["arguments"] as? [String: Any]) ?? [:]
        let (text, isError): (String, Bool)
        if let library, let capture {
            (text, isError) = await WikiMCPTools.call(
                name: name, arguments: arguments, library: library, capture: capture
            )
        } else {
            (text, isError) = (unavailableReason ?? Self.appNotRunningMessage, true)
        }
        var content: [String: Any] = [
            "content": [["type": "text", "text": text]],
            "isError": isError,
        ]
        if modern {
            content["resultType"] = "complete"
            content["_meta"] = serverInfoMeta
        }
        return successResponse(id: id, result: content)
    }

    // MARK: 响应拼装

    private func successResponse(id: Any?, result: [String: Any]) -> String {
        encode(["jsonrpc": "2.0", "id": id ?? NSNull(), "result": result])
    }

    private func errorResponse(id: Any?, code: Int, message: String, data: [String: Any]? = nil) -> String {
        var error: [String: Any] = ["code": code, "message": message]
        if let data {
            error["data"] = data
        }
        return encode(["jsonrpc": "2.0", "id": id ?? NSNull(), "error": error])
    }

    private func encode(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes]) else {
            return #"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Internal error"}}"#
        }
        return String(decoding: data, as: UTF8.self)
    }
}

/// 跨隔离域传递单次行结果：写发生在主线程、读发生在后台线程 semaphore.wait() 之后（happens-before）。
private final nonisolated class LineResultBox: @unchecked Sendable {
    var value: String?
}
