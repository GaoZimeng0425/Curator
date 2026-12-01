@testable import Curator
import XCTest

// MARK: - multipart 状态机（C-4 / T2 / NFR7.8：单遍、白名单、流式超限）

/// 为什么 @MainActor：finish() 定形构造 CapturePayload（C2 契约形状在主 target
/// 默认隔离下是 MainActor 隔离）；feed 保持任意上下文可调（服务端收体线程）。
@MainActor final class MultipartParserTests: XCTestCase {
    private let boundary = "curator-u3-test-boundary"

    /// multipart 部件的测试合成形状（沿 ServiceHarness 约定：tuple 超 2 元是 lint 红线）。
    private struct Part {
        let name: String
        let filename: String?
        let contentType: String?
        let body: Data

        init(_ name: String, _ filename: String? = nil, _ contentType: String? = nil, _ body: Data) {
            self.name = name
            self.filename = filename
            self.contentType = contentType
            self.body = body
        }
    }

    private func multipartBody(parts: [Part]) -> Data {
        var data = Data()
        for part in parts {
            data.append(Data("--\(boundary)\r\n".utf8))
            var disposition = "Content-Disposition: form-data; name=\"\(part.name)\""
            if let filename = part.filename {
                disposition += "; filename=\"\(filename)\""
            }
            data.append(Data("\(disposition)\r\n".utf8))
            if let contentType = part.contentType {
                data.append(Data("Content-Type: \(contentType)\r\n".utf8))
            }
            data.append(Data("\r\n".utf8))
            data.append(part.body)
            data.append(Data("\r\n".utf8))
        }
        data.append(Data("--\(boundary)--\r\n".utf8))
        return data
    }

    /// 流式喂入（测试锚点：状态机必须能按任意切分消费，不假设一次到齐）。
    private func parseStreamed(
        _ body: Data, chunkSize: Int = 7,
        onIgnoredPart: ((String) -> Void)? = nil
    ) throws -> CaptureMultipart {
        let parser = MultipartParser(boundary: boundary, onIgnoredPart: onIgnoredPart)
        var offset = 0
        while offset < body.count {
            let end = min(offset + chunkSize, body.count)
            try parser.feed(body.subdata(in: offset ..< end))
            offset = end
        }
        return try parser.finish()
    }

    private func payloadJSON(_ text: String) -> Data {
        Data(text.utf8)
    }

    /// 合法 multipart（payload JSON + image 二进制）：解析出 CapturePayload 与 imageBytes。
    func testValidMultipartParsesPayloadAndImage() throws {
        let imageBytes = Data([0x89, 0x50, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01, 0xFE, 0xFF])
        let body = multipartBody(parts: [
            Part(
                "payload", nil, "application/json",
                payloadJSON(#"{"source":"url","value":"https://example.com/a","tags":["AI"],"note":"看这篇"}"#)
            ),
            Part("image", "shot.png", "application/octet-stream", imageBytes),
        ])

        let parsed = try parseStreamed(body)

        XCTAssertEqual(parsed.payload.source, .url)
        XCTAssertEqual(parsed.payload.value, "https://example.com/a")
        XCTAssertEqual(parsed.payload.tags, ["AI"])
        XCTAssertEqual(parsed.payload.note, "看这篇")
        XCTAssertNil(parsed.payload.suggestedType, "未传类型交给服务端识别（BR2.1）")
        XCTAssertEqual(parsed.imageBytes, imageBytes)
    }

    /// 无 image 部件（URL/文本分享形态）：imageBytes 为 nil，payload 照常解析。
    func testPayloadOnlyMultipartHasNoImageBytes() throws {
        let body = multipartBody(parts: [
            Part("payload", nil, nil, payloadJSON(#"{"source":"name","value":"Swift 全家桶"}"#)),
        ])

        let parsed = try parseStreamed(body)

        XCTAssertEqual(parsed.payload.source, .name)
        XCTAssertNil(parsed.imageBytes)
    }

    /// 手机端收藏来源列表里的条目（2026-11-29）：payload 带清单自带的封面、并声明只收元数据——两个键都要解出来；
    /// 旧客户端不带这两个键时是 nil / false（既有路径零变化）。
    func testPayloadCarriesCoverAndSkipBodyExtraction() throws {
        let collected = try parseStreamed(multipartBody(parts: [
            Part(
                "payload", nil, nil,
                payloadJSON(
                    #"{"source":"url","value":"https://www.bilibili.com/video/BV1GJ411x7h7","title":"视频标题","cover":"https://i0.hdslb.com/a.jpg","tags":["稍后再看"],"skipBodyExtraction":true}"#
                )
            ),
        ]))

        XCTAssertEqual(collected.payload.cover, "https://i0.hdslb.com/a.jpg")
        XCTAssertEqual(collected.payload.skipBodyExtraction, true)
        XCTAssertEqual(collected.title, "视频标题", "标题照旧留在解析结果的暂存字段上（BR3.10），不进载荷")
        XCTAssertEqual(collected.payload.tags, ["稍后再看"])

        let legacy = try parseStreamed(multipartBody(parts: [
            Part("payload", nil, nil, payloadJSON(#"{"source":"name","value":"旧客户端"}"#)),
        ]))
        XCTAssertNil(legacy.payload.cover, "不带这个键 = nil")
        XCTAssertFalse(legacy.payload.skipBodyExtraction, "不带这个键 = false")
    }

    /// 图片字节内含 boundary 形态的子串：只有完整定界行才算分隔——二进制载荷不被腰斩。
    func testBinaryPayloadContainingBoundaryLookalikeStaysIntact() throws {
        let imageBytes = Data("--\(boundary)".utf8) + Data([0x0D, 0x0A]) + Data("--\(boundary.prefix(4))".utf8)
        let body = multipartBody(parts: [
            Part("payload", nil, nil, payloadJSON(#"{"source":"imageData","value":"截图"}"#)),
            Part("image", "x.png", nil, imageBytes),
        ])

        let parsed = try parseStreamed(body, chunkSize: 3)

        XCTAssertEqual(parsed.imageBytes, imageBytes, "类 boundary 子串不得误判为定界")
    }

    /// BR3.6：payload 坏 JSON → .badPayload（400 语义）。
    func testBrokenPayloadJSONFailsAsBadPayload() {
        let body = multipartBody(parts: [
            Part("payload", nil, nil, Data("not-json{{".utf8)),
        ])

        XCTAssertThrowsError(try parseStreamed(body)) { error in
            XCTAssertEqual(error as? MultipartParseError, .badPayload)
        }
    }

    /// payload 部件整个缺失（payload 必填）：同样 400 语义，不静默成空载荷。
    func testMissingPayloadPartFailsAsBadPayload() {
        let body = multipartBody(parts: [
            Part("image", "x.png", nil, Data([0x00, 0x01])),
        ])

        XCTAssertThrowsError(try parseStreamed(body)) { error in
            XCTAssertEqual(error as? MultipartParseError, .badPayload)
        }
    }

    /// NFR7.8：未知部件名忽略不失败，留痕闭包可观察（前向兼容：u7 popup 增字段不炸通道）。
    func testUnknownPartIgnoredWithTrace() throws {
        var ignoredNames: [String] = []
        let body = multipartBody(parts: [
            Part("payload", nil, nil, payloadJSON(#"{"source":"url","value":"https://e.com/a"}"#)),
            Part("screenshotRetina", "y.png", nil, Data([0x09])),
            Part("mystery", nil, nil, Data("ignored-content".utf8)),
        ])

        let parsed = try parseStreamed(body, onIgnoredPart: { ignoredNames.append($0) })

        XCTAssertEqual(parsed.payload.value, "https://e.com/a", "未知部件不影响白名单部件")
        XCTAssertNil(parsed.imageBytes, "非白名单部件的字节不进载荷")
        XCTAssertEqual(ignoredNames, ["screenshotRetina", "mystery"], "未知部件逐一留痕")
    }

    /// BR3.10：payload JSON 携带 C2 之外的 body/title/favicon——暂存可读、不报错不进编排。
    func testExtensionFieldsStashedAndReadable() throws {
        let body = multipartBody(parts: [
            Part(
                "payload", nil, nil,
                payloadJSON(
                    #"{"source":"url","value":"https://e.com/b","body":"正文段落","title":"预取标题","favicon":"data:image/png;base64,xxx"}"#
                )
            ),
        ])

        let parsed = try parseStreamed(body)

        XCTAssertEqual(parsed.body, "正文段落")
        XCTAssertEqual(parsed.title, "预取标题")
        XCTAssertEqual(parsed.favicon, "data:image/png;base64,xxx")
        XCTAssertEqual(parsed.payload.value, "https://e.com/b", "C2 形状照常映射")
    }

    /// BR3.6：image 超 10MB → .tooLarge（413 语义）——在喂入途中即抛，
    /// 不等整个请求体收完（服务端据此先回 413 再断连）。
    func testImageOver10MBThrowsTooLargeDuringFeed() {
        let overLimit = MultipartParser.imageByteLimit + 1
        let header = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"payload\"\r\n\r\n".utf8)
            + payloadJSON(#"{"source":"imageData","value":"大图"}"#)
            + Data("\r\n--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"\r\n\r\n".utf8)
        let body = header + Data(repeating: 0xAB, count: overLimit)

        let parser = MultipartParser(boundary: boundary)
        var offset = 0
        var thrown: MultipartParseError?
        while offset < body.count {
            let end = min(offset + 64 * 1024, body.count)
            do {
                try parser.feed(body.subdata(in: offset ..< end))
            } catch let error as MultipartParseError {
                thrown = error
                break
            } catch {
                XCTFail("只允许 MultipartParseError，实际 \(error)")
                return
            }
            offset = end
        }

        XCTAssertEqual(thrown, .tooLarge, "超限必须在 feed 途中即抛（不等收完）")
    }
}
