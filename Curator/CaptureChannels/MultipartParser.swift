import Foundation

// MARK: - C4 中间形态（entities.md CaptureMultipart）

/// /capture 请求体的解析产物：payload（C2 形状）+ imageBytes + C4 扩展字段暂存。
/// body/title/favicon 在 C2 additive 增补落地前只到这里——不进编排、不报错（BR3.10）。
struct CaptureMultipart {
    var payload: CapturePayload
    var imageBytes: Data?
    var body: String?
    var title: String?
    var favicon: String?
}

// MARK: - 解析错误（对齐 BR3.6 的两个响应语义）

/// 错误即响应码：badPayload → 400，tooLarge → 413——通道层不区分更细的失败原因，
/// 客户端（扩展/u7）按状态码映射失败态（BR3.8/W5）。
nonisolated enum MultipartParseError: Error, Equatable {
    /// payload 文本字段反序列化为 CapturePayload 失败（或部件缺失/流未闭合）
    case badPayload
    /// image 部件超过 10MB 上限——喂入途中即抛，服务端据此先回 413 再断连（R-03）
    case tooLarge
}

// MARK: - 单遍流式状态机（NFR7.8）

/// 为什么流式 feed：image 上限 10MB，超限必须在收满之前可判定（413 先回再断连），
/// 「一次收齐再解析」会把超限体整个吃进内存。状态机所有权随阶段移交：
/// 收体阶段归引擎线程（feed 不碰任何 MainActor 类型），finish 移交编排层。
final nonisolated class MultipartParser: @unchecked Sendable {
    /// C4 契约：图片部件 10MB 上限（超限 413，不落盘）。
    static let imageByteLimit = 10 * 1024 * 1024

    /// payload 文本部件的防御性上限：契约里它是小 JSON，
    /// 超过即按坏载荷拒绝，不给恶意超大文本部件无界吃内存的口子。
    static let payloadByteLimit = 1024 * 1024

    private enum Phase {
        case preamble
        case afterBoundary
        case partHeaders
        case partBody
        case finished
    }

    private enum PartKind {
        case payload
        case image
        case ignored
    }

    private let boundaryData: Data
    /// 部件体定界符含前置 CRLF：part 内容与定界之间必然隔着 \r\n（RFC 2046），
    /// 用它定位就不会把内容里的 "--boundary" 形态子串误判成分隔。
    private let delimiterData: Data
    private let onIgnoredPart: ((String) -> Void)?

    private var buffer = Data()
    private var phase: Phase = .preamble
    private var currentPart: PartKind = .ignored
    private var payloadBytes = Data()
    private var imageBytes = Data()
    private var sawPayloadPart = false
    private var sawImagePart = false

    init(boundary: String, onIgnoredPart: ((String) -> Void)? = nil) {
        boundaryData = Data("--\(boundary)".utf8)
        delimiterData = Data("\r\n--\(boundary)".utf8)
        self.onIgnoredPart = onIgnoredPart
    }

    /// 从 Content-Type 头取 boundary（服务端入口形态）。
    convenience init(contentType: String, onIgnoredPart: ((String) -> Void)? = nil) {
        // 不引正则：boundary= 后到分号/结尾，去引号即为值——头是小输入，逐字符够快
        let key = "boundary="
        guard let range = contentType.range(of: key) else {
            self.init(boundary: "", onIgnoredPart: onIgnoredPart)
            return
        }
        var value = contentType[range.upperBound...]
        if let separator = value.firstIndex(of: ";") {
            value = value[..<separator]
        }
        self.init(
            boundary: value.trimmingCharacters(in: CharacterSet(charactersIn: " \"")),
            onIgnoredPart: onIgnoredPart
        )
    }

    // MARK: 流式喂入

    /// 按任意切分消费字节；image 累计超限在喂入途中即抛 tooLarge（不等收完）。
    func feed(_ chunk: Data) throws {
        guard phase != .finished else { return }
        buffer.append(chunk)
        try drain()
    }

    /// 收体完成后的终结点：必须整个体喂完（流闭合）才能定形。
    /// 为什么 @MainActor：这里构造 CapturePayload（u2 契约形状，MainActor 隔离）——
    /// 收体阶段的 feed 保持非隔离，只有定形这步归编排层。
    @MainActor
    func finish() throws -> CaptureMultipart {
        guard phase == .finished, sawPayloadPart,
              let wire = try? JSONDecoder().decode(CapturePayloadWire.self, from: payloadBytes)
        else {
            throw MultipartParseError.badPayload
        }
        return CaptureMultipart(
            payload: wire.payload,
            imageBytes: sawImagePart ? imageBytes : nil,
            body: wire.body,
            title: wire.title,
            favicon: wire.favicon
        )
    }

    // MARK: 状态机主体

    private func drain() throws {
        while true {
            switch phase {
            case .preamble:
                guard let range = buffer.range(of: boundaryData) else {
                    holdBackPossiblePrefix(of: boundaryData)
                    return
                }
                buffer.removeSubrange(..<range.upperBound)
                phase = .afterBoundary

            case .afterBoundary:
                if buffer.starts(with: Data("--".utf8)) {
                    phase = .finished
                    buffer.removeAll()
                } else if buffer.starts(with: Data("\r\n".utf8)) {
                    buffer.removeFirst(2)
                    phase = .partHeaders
                } else if buffer.count >= 2 {
                    // boundary 行后既不是 "--" 也不是 CRLF——坏格式，快速失败
                    throw MultipartParseError.badPayload
                } else {
                    return // 等 chunk 补齐 2 字节
                }

            case .partHeaders:
                guard let range = buffer.range(of: Data("\r\n\r\n".utf8)) else {
                    // 头部也有防御性上限：无 \r\n\r\n 的无界头就是坏载荷
                    if buffer.count > Self.payloadByteLimit {
                        throw MultipartParseError.badPayload
                    }
                    return
                }
                let headerBlock = String(data: buffer[..<range.lowerBound], encoding: .utf8) ?? ""
                buffer.removeSubrange(..<range.upperBound)
                beginPart(headerBlock: headerBlock)
                phase = .partBody

            case .partBody:
                if let range = buffer.range(of: delimiterData) {
                    try appendContent(Data(buffer[..<range.lowerBound]))
                    buffer.removeSubrange(..<range.upperBound)
                    phase = .afterBoundary
                } else {
                    try emitSafeBodyPrefix()
                    return // 无完整定界符：留尾等下一 chunk
                }

            case .finished:
                buffer.removeAll()
                return
            }
        }
    }

    // MARK: 部件分派（白名单 NFR7.8）

    private func beginPart(headerBlock: String) {
        let name = Self.partName(inHeaderBlock: headerBlock) ?? "<unnamed>"
        switch name {
        case "payload":
            currentPart = .payload
            payloadBytes = Data()
            sawPayloadPart = true
        case "image":
            currentPart = .image
            imageBytes = Data()
            sawImagePart = true
        default:
            // 未知部件忽略 + 留痕不失败：u7 popup 未来加字段不炸旧服务端（前向兼容）
            currentPart = .ignored
            onIgnoredPart?(name)
        }
    }

    private static func partName(inHeaderBlock headerBlock: String) -> String? {
        for line in headerBlock.components(separatedBy: "\r\n") {
            guard line.lowercased().hasPrefix("content-disposition:") else { continue }
            guard let opening = line.range(of: "name=\"") else { return nil }
            let rest = line[opening.upperBound...]
            guard let closing = rest.firstIndex(of: "\"") else { return nil }
            return String(rest[..<closing])
        }
        return nil
    }

    // MARK: 字节累计（image 计数在 append 之前——超限不缓存）

    private func appendContent(_ content: Data) throws {
        switch currentPart {
        case .payload:
            payloadBytes.append(content)
            if payloadBytes.count > Self.payloadByteLimit {
                throw MultipartParseError.badPayload
            }
        case .image:
            // 不缓存超限体：先计数后入存，超限即抛——缓冲里只剩已喂入的界内字节
            if imageBytes.count + content.count > Self.imageByteLimit {
                throw MultipartParseError.tooLarge
            }
            imageBytes.append(content)
        case .ignored:
            break
        }
    }

    /// 无完整定界符时，只能放出「不可能再成为定界符前缀」的安全前缀：
    /// 保留缓冲尾部与定界符的最长公共前后缀，其余计入当前部件。
    private func emitSafeBodyPrefix() throws {
        let holdbackLength = longestSuffixMatchingDelimiterPrefix()
        let emitLength = buffer.count - holdbackLength
        guard emitLength > 0 else { return }
        try appendContent(Data(buffer.prefix(emitLength)))
        buffer.removeFirst(emitLength)
    }

    private func longestSuffixMatchingDelimiterPrefix() -> Int {
        let maxLength = min(delimiterData.count - 1, buffer.count)
        var length = maxLength
        while length > 0 {
            if buffer.suffix(length) == delimiterData.prefix(length) {
                return length
            }
            length -= 1
        }
        return 0
    }

    private func holdBackPossiblePrefix(of token: Data) {
        let maxLength = min(token.count - 1, buffer.count)
        var length = maxLength
        while length > 0 {
            if buffer.suffix(length) == token.prefix(length) {
                buffer.removeFirst(buffer.count - length)
                return
            }
            length -= 1
        }
        buffer.removeAll()
    }
}

// MARK: - C4 wire 形状（payload 部件 JSON ↔ C2 CapturePayload）

/// 为什么桥接 DTO 而不给 CapturePayload 加 Codable：C2 形状冻结于契约 v1（u2 拥有），
/// C4 的 wire 编解码是 u3 自己的边界责任；body/title/favicon 留在桥上（BR3.10）。
private nonisolated struct CapturePayloadWire: Decodable {
    let source: CaptureSource
    let value: String
    let suggestedType: ItemType?
    let note: String?
    let tags: [String]?
    let comboItems: [String]?
    let purpose: String?
    let body: String?
    let title: String?
    let favicon: String?
    /// 封面图地址（2026-11-29，手机端收藏来源列表里的条目时带上清单自带的封面）：
    /// 旧客户端不携带 → nil；旧服务端遇新键按未知键忽略——双向前向兼容（同 destDir）。
    let cover: String?
    /// 可选目的地目录（FR1.6 · 2026-11-23 编排裁定）：旧客户端不携带 → nil
    /// （落 `_inbox/`）；旧服务端遇新客户端的该键按未知键忽略——双向前向兼容。
    let destDir: String?
    /// 只收元数据、不派后台正文提取（2026-11-29，同 cover）：旧客户端不携带 → false
    let skipBodyExtraction: Bool?

    var payload: CapturePayload {
        CapturePayload(
            source: source,
            value: value,
            suggestedType: suggestedType,
            note: note,
            tags: tags ?? [],
            comboItems: comboItems,
            purpose: purpose,
            cover: cover,
            destDir: destDir,
            skipBodyExtraction: skipBodyExtraction ?? false
        )
    }
}
