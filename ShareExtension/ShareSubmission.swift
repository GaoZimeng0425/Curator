import Foundation
import UniformTypeIdentifiers

// MARK: - 扩展侧结果（entities.md ShareResult）

/// wire outcome 的轻量语义。为什么不重建 CaptureOutcome/LibraryItem：
/// 扩展 UI 的成功语义只有「✓ 自动关」（DESIGN v5 ExtensionPopup），
/// 从 JSON 造一个 SwiftData 假对象比不带更糟——真条目在主应用的库里。
enum ShareCaptureKind: Equatable {
    case created
    case existing
}

enum ShareResult: Equatable {
    case captured(kind: ShareCaptureKind)
    case failed(reason: ShareFailureReason)
}

// MARK: - W5 提交编排（Q1=A：单次尝试、不排队、不缓存、不自动重试）

/// 进程外提交编排：载荷转换（BR3.9）→ 现读目录 → 单次 POST → 结果/失败态。
/// 两注入接缝（NFR5.2 口径）是测试与生产的唯一分界：
/// directoryReader 现读、submitter 只打回环（接缝处可断言 host）。
struct ShareSubmission {
    typealias DirectoryReader = () -> ChannelDirectory?
    typealias Submitter = (URL, Data) async throws -> (Data, HTTPURLResponse)

    /// 客户端等待上限：与服务端 5s 处理预算对齐（W5.4）——
    /// 连接拒绝毫秒级失败，超时按 channelUnreachable 呈现。
    static let requestTimeoutSeconds: TimeInterval = 5

    /// C4 wire 的 multipart boundary。
    static let boundary = "curator-share-extension"

    private let directoryReader: DirectoryReader
    private let submitter: Submitter

    init(directoryReader: @escaping DirectoryReader, submitter: @escaping Submitter) {
        self.directoryReader = directoryReader
        self.submitter = submitter
    }

    // MARK: 提交入口

    /// 分享项入口：先转换再提交；无可转换项 → invalidItem 即时失败（不静默丢）。
    func submitSharedItem(_ providers: [NSItemProvider]) async -> ShareResult {
        guard let payload = await Self.payload(from: providers) else {
            return .failed(reason: .invalidItem)
        }
        return await submit(payload: payload)
    }

    /// 已有载荷的提交入口（面板/测试复用同一编排）。
    func submit(payload: CapturePayload) async -> ShareResult {
        // 现读目录（每次唤起，不缓存，W5.3）：目录缺失 = 主应用未运行
        guard let directory = directoryReader() else {
            return .failed(reason: .appNotRunning)
        }
        // 目的地只由目录结果构造——回环 only 的构造性保证（NFR7.7）
        let url = URL(string: "http://127.0.0.1:\(directory.port)/capture")!
        let body = Self.multipartBody(payload: payload)
        do {
            let (data, response) = try await submitter(url, body)
            guard (200 ..< 300).contains(response.statusCode) else {
                return .failed(reason: .serverRejected(status: response.statusCode))
            }
            return .captured(kind: Self.outcomeKind(in: data) ?? .created)
        } catch {
            // URLError 两分法：已连接但超时 = channelUnreachable；
            // 拒绝/断连/stale 目录 = appNotRunning（判定失败的唯一依据是提交结果本身）
            if let urlError = error as? URLError, urlError.code == .timedOut {
                return .failed(reason: .channelUnreachable)
            }
            return .failed(reason: .appNotRunning)
        }
    }

    // MARK: 载荷转换（BR3.9）

    /// 多类型并存按 URL > 图片 > 文本 取第一个可转换项；全部不可转换返回 nil。
    static func payload(from providers: [NSItemProvider]) async -> CapturePayload? {
        for provider in providers
            where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        {
            if let payload = await urlPayload(from: provider) {
                return payload
            }
        }
        for provider in providers
            where provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
        {
            if let payload = await imagePayload(from: provider) {
                return payload
            }
        }
        for provider in providers
            where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
        {
            if let payload = await textPayload(from: provider) {
                return payload
            }
        }
        return nil
    }

    /// 类型预览（仅展示，T6 共源）：复用主应用同一份 CaptureTypeInference 纯函数——
    /// 最终类型以服务端 BR2.1 识别为准，预览永远只是预览。
    static func previewType(for payload: CapturePayload) -> ItemType {
        CaptureTypeInference.infer(payload)
    }

    // MARK: 三类项的转换（同一 UTI 在不同来源下给 URL/NSData/NSString 多种形态）

    private static func urlPayload(from provider: NSItemProvider) async -> CapturePayload? {
        guard
            let item = try? await provider.loadItem(
                forTypeIdentifier: UTType.url.identifier, options: nil
            ),
            let urlString = string(from: item)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !urlString.isEmpty
        else { return nil }
        // suggestedType 留空（BR3.9）：类型由服务端识别
        return CapturePayload(source: .url, value: urlString)
    }

    private static func imagePayload(from provider: NSItemProvider) async -> CapturePayload? {
        // loadDataRepresentation 的 async 便捷重载在当前 SDK 下不可见，
        // continuation 包 completionHandler（与主应用 DropDestination 同型）。
        let data = await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
        guard let data, !data.isEmpty else { return nil }
        return CapturePayload(
            source: .imageData,
            value: provider.suggestedName ?? "分享图片",
            imageBytes: data
        )
    }

    private static func textPayload(from provider: NSItemProvider) async -> CapturePayload? {
        guard
            let item = try? await provider.loadItem(
                forTypeIdentifier: UTType.plainText.identifier, options: nil
            ),
            let text = string(from: item)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        else { return nil }
        // 可解析为 http(s) URL 则按 url，否则 name（BR3.9）——
        // 要求 scheme：URL(string:) 对中文/含空格文本会给出无 scheme 的相对形态
        if let url = webURL(fromText: text) {
            return CapturePayload(source: .url, value: url)
        }
        return CapturePayload(source: .name, value: text)
    }

    private static func webURL(fromText text: String) -> String? {
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { return nil }
        return url.absoluteString
    }

    private static func string(from item: (any NSSecureCoding)?) -> String? {
        switch item {
        case let url as URL: url.absoluteString
        case let data as Data: String(data: data, encoding: .utf8)
        case let string as String: string
        default: nil
        }
    }

    // MARK: C4 wire 构造

    /// multipart body：payload JSON 部件 + 可选 image 二进制部件。
    /// token 不在体内——鉴权走 X-Curator-Token 头（C4 契约）。
    static func multipartBody(payload: CapturePayload) -> Data {
        var json: [String: Any] = [
            "source": payload.source.rawValue,
            "value": payload.value,
        ]
        if let suggestedType = payload.suggestedType {
            json["suggestedType"] = suggestedType.rawValue
        }
        if let note = payload.note {
            json["note"] = note
        }
        if !payload.tags.isEmpty {
            json["tags"] = payload.tags
        }
        if let comboItems = payload.comboItems {
            json["comboItems"] = comboItems
        }
        if let purpose = payload.purpose {
            json["purpose"] = purpose
        }
        let payloadJSON = (try? JSONSerialization.data(withJSONObject: json)) ?? Data()

        var data = Data()
        data.append(Data("--\(boundary)\r\n".utf8))
        data.append(Data("Content-Disposition: form-data; name=\"payload\"\r\n".utf8))
        data.append(Data("Content-Type: application/json\r\n\r\n".utf8))
        data.append(payloadJSON)
        data.append(Data("\r\n".utf8))
        if let imageBytes = payload.imageBytes {
            data.append(Data("--\(boundary)\r\n".utf8))
            data.append(
                Data("Content-Disposition: form-data; name=\"image\"; filename=\"image\"\r\n".utf8)
            )
            data.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
            data.append(imageBytes)
            data.append(Data("\r\n".utf8))
        }
        data.append(Data("--\(boundary)--\r\n".utf8))
        return data
    }

    private static func outcomeKind(in data: Data) -> ShareCaptureKind? {
        guard
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let outcome = object["outcome"] as? String
        else { return nil }
        return outcome == "existing" ? .existing : .created
    }
}

// MARK: - 生产接缝（扩展进程组合根）

extension ShareSubmission {
    /// 生产 directoryReader：每次唤起现读 App Group 的 channel.json（不缓存，W5.3）。
    /// store 参数是测试注入口（临时目录基路径），生产调用不传即默认容器。
    static func channelDirectoryReader(store: ChannelDirectoryStore = ChannelDirectoryStore()) -> DirectoryReader {
        { store.read() }
    }

    /// 生产 submitter：单次 POST，5s 请求级超时；只发往 directoryReader 给出的回环地址。
    /// 为什么发送侧再现读一次目录：接缝形状冻结为 (URL, Data)，鉴权头不进接缝——
    /// 两次现读同一文件语义等价于一次快照，仍零缓存（stale 目录时两读一致失效）。
    static func loopbackSubmitter(directoryReader: @escaping DirectoryReader) -> Submitter {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = requestTimeoutSeconds
        configuration.timeoutIntervalForResource = requestTimeoutSeconds + 1
        let session = URLSession(configuration: configuration)
        return { url, body in
            guard let directory = directoryReader() else {
                // 目录读不到 → 视同连接拒绝（appNotRunning 语义，BR3.8）
                throw URLError(.cannotConnectToHost)
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue(
                "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type"
            )
            request.setValue(directory.token, forHTTPHeaderField: "X-Curator-Token")
            request.httpBody = body
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            return (data, http)
        }
    }
}
