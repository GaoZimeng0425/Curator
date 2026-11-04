@testable import Curator
import XCTest

// MARK: - 端口契约（契约 C2 capture port：u2 拥有，u3/u4 消费）

@MainActor final class CapturePortTests: XCTestCase {
    /// 契约 C2 冻结形状：created(WikiItem, degradedMetadata:)/existing(WikiItem) 两 case。
    /// 带标签 pattern 匹配穷尽即编译期证明——标签名或 case 集漂移，本测试不再编译。
    func testCaptureOutcomeFrozenTwoCaseShape() throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "curator-c2-outcome-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = WikiLibrary(root: root)
        let saved = try library.create(WikiItem(
            id: WikiID.derive(from: "example.com/c2"),
            title: "契约条目",
            url: "https://example.com/c2",
            type: .article
        ))

        guard case let .created(createdItem, degradedMetadata: degraded) = WikiCaptureOutcome.created(
            saved, degradedMetadata: false
        ) else {
            return XCTFail("created 必须携带条目与 degradedMetadata 标志")
        }
        XCTAssertEqual(createdItem.canonicalKey, saved.canonicalKey)
        XCTAssertFalse(degraded)

        guard case let .existing(existingItem) = WikiCaptureOutcome.existing(saved) else {
            return XCTFail("existing 必须携带既有条目")
        }
        XCTAssertEqual(existingItem.canonicalKey, saved.canonicalKey)
    }

    /// C2 提供方就位：WikiCaptureService 实现收录提交端口（通道只依赖协议）。
    func testWikiCaptureServiceImplementsCaptureSubmitting() {
        XCTAssertTrue(
            WikiCaptureService.self is any WikiCaptureSubmitting.Type,
            "契约 C2 的实现归宿是 WikiCaptureService"
        )
    }

    /// C2 输入完整形状：八个字段全部可经 CapturePayload 携带（multipart/面板同一形状）。
    func testCapturePayloadCarriesCompleteC2InputShape() {
        let payload = CapturePayload(
            source: .url,
            value: "https://example.com/a",
            imageBytes: Data([0x89]),
            suggestedType: .article,
            note: "备注",
            tags: ["标签"],
            comboItems: ["Swift", "SwiftUI"],
            purpose: "用途一句话"
        )

        XCTAssertEqual(payload.source, .url)
        XCTAssertEqual(payload.value, "https://example.com/a")
        XCTAssertEqual(payload.imageBytes, Data([0x89]))
        XCTAssertEqual(payload.suggestedType, .article)
        XCTAssertEqual(payload.note, "备注")
        XCTAssertEqual(payload.tags, ["标签"])
        XCTAssertEqual(payload.comboItems, ["Swift", "SwiftUI"])
        XCTAssertEqual(payload.purpose, "用途一句话")
    }
}
