@testable import Curator
import UniformTypeIdentifiers
import XCTest

// MARK: - 分享提交编排（W5 / BR3.8 / BR3.9 / T7⑤⑥）

@MainActor final class ShareSubmissionTests: XCTestCase {
    private let directory = ChannelDirectory(port: 45678, token: "share-test-token", pid: 99)

    // MARK: 测试合成器（真实 NSItemProvider——扩展进程同一条取载荷路径）

    private func urlProvider(_ urlString: String) -> NSItemProvider {
        dataProvider(Data(urlString.utf8), type: .url)
    }

    private func textProvider(_ text: String) -> NSItemProvider {
        dataProvider(Data(text.utf8), type: .plainText)
    }

    private func imageProvider(_ bytes: Data, fileName: String?) -> NSItemProvider {
        let provider = dataProvider(bytes, type: .image)
        provider.suggestedName = fileName
        return provider
    }

    private func dataProvider(_ data: Data, type: UTType) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(
            forTypeIdentifier: type.identifier, visibility: .all
        ) { completion in
            completion(data, nil)
            return nil
        }
        return provider
    }

    private func makeSubmission(
        directory: ChannelDirectory? = nil,
        submitter: @escaping ShareSubmission.Submitter
    ) -> ShareSubmission {
        let sealedDirectory = directory
        return ShareSubmission(
            directoryReader: { sealedDirectory },
            submitter: submitter
        )
    }

    private func httpResponse(url: URL, status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
    }

    // MARK: 载荷转换（BR3.9）

    /// URL 项 → source=.url，suggestedType 留空（类型由服务端 BR2.1 识别）。
    func testURLItemConvertsToURLPayloadWithEmptySuggestedType() async throws {
        let payload = await ShareSubmission.payload(from: [urlProvider("https://example.com/shared")])

        let converted = try XCTUnwrap(payload)
        XCTAssertEqual(converted.source, .url)
        XCTAssertEqual(converted.value, "https://example.com/shared")
        XCTAssertNil(converted.suggestedType, "扩展不预定类型（预览仅展示，最终以服务端识别为准）")
    }

    /// 纯文本：可解析为 URL 则 .url，否则 .name。
    func testPlainTextConvertsToURLWhenParseableElseName() async throws {
        let asURL = await ShareSubmission.payload(from: [textProvider("https://example.com/from-text")])
        XCTAssertEqual(try XCTUnwrap(asURL).source, .url)

        let asName = await ShareSubmission.payload(from: [textProvider("Swift 全家桶笔记")])
        let namePayload = try XCTUnwrap(asName)
        XCTAssertEqual(namePayload.source, .name)
        XCTAssertEqual(namePayload.value, "Swift 全家桶笔记")
    }

    /// 图片文件 → .imageData 且 bytes 完整读入。
    func testImageFileConvertsToImageDataWithBytes() async throws {
        let bytes = Data([0x89, 0x50, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02])
        let payload = await ShareSubmission.payload(
            from: [imageProvider(bytes, fileName: "设计稿.png")]
        )

        let converted = try XCTUnwrap(payload)
        XCTAssertEqual(converted.source, .imageData)
        XCTAssertEqual(converted.imageBytes, bytes, "图片字节必须完整读入（零静默截断）")
    }

    /// 多类型并存按 URL > 图片 > 文本取第一个可转换项（BR3.9）。
    func testMixedItemsPreferURLOverImageOverText() async throws {
        let mixed = await ShareSubmission.payload(from: [
            textProvider("只是备注文本"),
            imageProvider(Data([0x00]), fileName: nil),
            urlProvider("https://example.com/wins"),
        ])
        XCTAssertEqual(try XCTUnwrap(mixed).source, .url)

        let imageOverText = await ShareSubmission.payload(from: [
            textProvider("文本垫底"),
            imageProvider(Data([0xAB]), fileName: "图.png"),
        ])
        XCTAssertEqual(try XCTUnwrap(imageOverText).source, .imageData)
    }

    /// 无可用项 → nil → invalidItem 即时失败（不静默丢）。
    func testUnusableItemsReturnNilForInvalidItem() async {
        let pdfOnly = await ShareSubmission.payload(from: [
            dataProvider(Data("%PDF-1.4".utf8), type: .pdf),
        ])
        XCTAssertNil(pdfOnly, "不支持的类型不得转换出载荷")

        let empty = await ShareSubmission.payload(from: [])
        XCTAssertNil(empty)
    }

    // MARK: 提交编排五路（T7⑤ 注入接缝）

    /// 目录缺失 → appNotRunning，且不发起任何提交（单次尝试语义的前半段）。
    func testMissingDirectoryFailsAsAppNotRunningWithoutSubmitting() async {
        var submitCalls = 0
        let submission = makeSubmission(directory: nil) { _, _ in
            submitCalls += 1
            throw URLError(.cannotConnectToHost)
        }

        let result = await submission.submit(
            payload: CapturePayload(source: .url, value: "https://example.com/x")
        )

        guard case let .failed(reason) = result else {
            return XCTFail("目录缺失必须失败")
        }
        XCTAssertEqual(reason, .appNotRunning)
        XCTAssertEqual(submitCalls, 0, "目录缺失时不得发请求（stale 判定起点）")
    }

    /// 连接拒绝（含 stale 目录）→ appNotRunning。
    func testConnectionRefusedFailsAsAppNotRunning() async {
        let submission = makeSubmission(directory: directory) { _, _ in
            throw URLError(.cannotConnectToHost)
        }

        let result = await submission.submit(
            payload: CapturePayload(source: .url, value: "https://example.com/y")
        )

        XCTAssertEqual(result, .failed(reason: .appNotRunning))
    }

    /// 已连接但响应超 5s → channelUnreachable（客户端断开按失败呈现）。
    func testResponseTimeoutFailsAsChannelUnreachable() async {
        let submission = makeSubmission(directory: directory) { _, _ in
            throw URLError(.timedOut)
        }
        XCTAssertEqual(ShareSubmission.requestTimeoutSeconds, 5, "与与服务端处理上限对齐（W5.4）")

        let result = await submission.submit(
            payload: CapturePayload(source: .url, value: "https://example.com/slow")
        )

        XCTAssertEqual(result, .failed(reason: .channelUnreachable))
    }

    /// 401/400/413/500 → serverRejected(status)——状态码原样透传给失败呈现。
    func testServerRejectionsMapStatusCode() async {
        for status in [401, 400, 413, 500] {
            let submission = makeSubmission(directory: directory) { [self] url, _ in
                (Data(), httpResponse(url: url, status: status))
            }
            let result = await submission.submit(
                payload: CapturePayload(source: .url, value: "https://example.com/rejected")
            )
            XCTAssertEqual(result, .failed(reason: .serverRejected(status: status)), "status=\(status)")
        }
    }

    /// 成功 → captured（wire 的 outcome 语义随行携带）；
    /// 接缝处断言 URL host == 127.0.0.1（NFR7.7 回环 only 观察点）。
    func testSuccessReturnsCapturedAndSubmitsToLoopbackOnly() async throws {
        var submittedURLs: [URL] = []
        let submission = makeSubmission(directory: directory) { [self] url, body in
            submittedURLs.append(url)
            XCTAssertFalse(body.isEmpty, "提交体是完整 multipart（payload+可选 image）")
            let bodyText = String(decoding: body, as: UTF8.self)
            XCTAssertTrue(bodyText.contains("example.com"), "载荷在提交体内（JSON 会转义斜杠，锚定主机名）")
            XCTAssertTrue(bodyText.contains("name=\"payload\""), "payload 部件形态符合 C4 wire")
            return (
                Data(#"{"outcome":"created","item":{"canonicalKey":"k"}}"#.utf8),
                httpResponse(url: url, status: 200)
            )
        }

        let result = await submission.submit(
            payload: CapturePayload(source: .url, value: "https://example.com/ok")
        )

        XCTAssertEqual(result, .captured(kind: .created))
        let url = try XCTUnwrap(submittedURLs.first)
        XCTAssertEqual(url.host, "127.0.0.1", "NFR7.7：只打回环，零出网")
        XCTAssertEqual(url.port, directory.port)
        XCTAssertEqual(url.path, "/capture")
    }

    /// 不可转换项经完整编排入口 → invalidItem（不静默丢，Q1=A 即时失败）。
    func testSubmitSharedItemWithUnusableProviderFailsInvalidItem() async {
        var submitCalls = 0
        let submission = makeSubmission { _, _ in
            submitCalls += 1
            throw URLError(.cannotConnectToHost)
        }

        let result = await submission.submitSharedItem([
            dataProvider(Data("%PDF".utf8), type: .pdf),
        ])

        XCTAssertEqual(result, .failed(reason: .invalidItem))
        XCTAssertEqual(submitCalls, 0, "转换失败连请求都不发")
    }

    // MARK: 类型预览共源（T6：仅展示，最终以服务端识别为准）

    func testTypePreviewUsesSharedCaptureTypeInference() {
        let video = ShareSubmission.previewType(
            for: CapturePayload(source: .url, value: "https://www.youtube.com/watch?v=x")
        )
        XCTAssertEqual(video, .videoLink, "共源视频域名清单（BR2.1 同一份纯函数）")

        let image = ShareSubmission.previewType(
            for: CapturePayload(source: .imageData, value: "图", imageBytes: Data([0x00]))
        )
        XCTAssertEqual(image, .designImage)
    }

    // MARK: 失败态映射纯函数（T7⑥ / NFR6.2）

    /// 四路失败态全部有文案 key 与「打开 Curator」动作——
    /// 静态文案+系统控件语义的唯一数据源（BR3.8/Q1=A）。
    func testFailureMappingCoversAllReasonsWithOpenCuratorAction() {
        let reasons: [ShareFailureReason] = [
            .appNotRunning,
            .channelUnreachable,
            .serverRejected(status: 401),
            .invalidItem,
        ]
        var seenKeys: Set<String> = []
        for reason in reasons {
            let presentation = ShareFailureMapping.presentation(for: reason)
            XCTAssertFalse(presentation.messageKey.isEmpty)
            XCTAssertFalse(presentation.message.isEmpty, "文案中文直写非空")
            XCTAssertTrue(
                presentation.showsOpenCurator,
                "\(reason)：任一失败态都给「打开 Curator」出口（W5.6）"
            )
            XCTAssertTrue(seenKeys.insert(presentation.messageKey).inserted, "文案 key 不得重复")
        }

        let rejected = ShareFailureMapping.presentation(for: .serverRejected(status: 413))
        XCTAssertTrue(rejected.message.contains("413"), "拒绝文案携带状态码")
    }

    // MARK: 零出网符号扫描（infra R-01 / NFR7.7）

    /// 扫描面 = `Curator/CaptureChannels/`（u3 主应用侧新源码目录）——断言其中
    /// 不出现 URLSession 出网符号；favicon/元数据出网属 u2 MetadataFetcher（不在
    /// 此目录）；NWListener 监听在 CaptureServer，属入站不在禁止清单；扩展侧
    /// ShareSubmission 的回环 POST 是目的地约束（上方 host 断言覆盖），不在本扫描面。
    /// 守卫型用例：读源码文件断言，漂移即红。
    func testU3MainAppSourcesContainNoOutboundNetworkSymbols() throws {
        let channelsDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Curator/CaptureChannels")
        let files = try FileManager.default.contentsOfDirectory(
            at: channelsDir, includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "u3 源码目录必须可发现（路径漂移即红）")

        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(
                source.contains("URLSession"),
                "\(file.lastPathComponent) 不得出现 URLSession 出网符号（NFR7.7）"
            )
        }
    }

    // MARK: 生产接缝端到端（真 URLSession × 真回环服务）

    /// 生产接缝的端到端往返：真 CaptureServer（临时目录 channel.json）+
    /// 生产 directoryReader/loopbackSubmitter（真 URLSession 单次 POST）——
    /// 载荷转换出的 multipart（含 image 部件）经 C4 wire 全程真往返后 captured。
    /// 这是扩展进程实际执行路径的唯一集成锚点（接缝单测之外补真 wire 面）。
    func testProductionSeamsRoundTripOverRealLoopback() async {
        let baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-u3-share-e2e-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: baseDir) }
        let directoryStore = ChannelDirectoryStore(baseURL: baseDir)
        let scripted = ScriptedSubmitter(root: baseDir.appending(path: "wiki"))
        // 随机端口注入保持封闭（生产默认固定端口，见 CaptureServerTests 固定口用例）
        let server = CaptureServer(
            submitter: scripted, directoryStore: directoryStore, portProvider: { 0 }
        )
        let started = server.start()
        defer { server.stop() }
        guard case let .running(directory) = started else {
            return XCTFail("端到端前置：真服务必须 running，实际 \(started)")
        }
        XCTAssertEqual(directoryStore.read(), directory, "扩展读的就是这份 channel.json")

        let submission = ShareSubmission(
            directoryReader: ShareSubmission.channelDirectoryReader(store: directoryStore),
            submitter: ShareSubmission.loopbackSubmitter()
        )
        let shareResult = await submission.submit(payload: CapturePayload(
            source: .imageData,
            value: "设计稿分享",
            imageBytes: Data([0x89, 0x50, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01])
        ))

        XCTAssertEqual(shareResult, .captured(kind: .created), "真 wire 往返必须成功收录")
        XCTAssertEqual(scripted.submitCount, 1, "单次转接（BR3.7/BR3.8）")
        XCTAssertEqual(scripted.entries.first?.title, "设计稿分享", "载荷字段经 wire 无损")
    }
}
