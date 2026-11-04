@testable import Curator
import XCTest

// MARK: - 端口契约（契约 C1 library core port / C2 预留接缝）

@MainActor final class LibraryCorePortTests: XCTestCase {
    /// 契约 C1 形状：消费单元（u2/u4/u5/u6）只允许经端口协议触碰数据核心——
    /// 全部核心操作（写/查/改/状态/快照）经 `any LibraryCorePort` 可达。
    func testCoreOperationsAreReachableThroughPort() throws {
        let port: any LibraryCorePort = ItemStore(inMemory: true)

        guard case .created = try port.upsert(ItemDraft(
            type: .article, title: "端口文章", url: "https://example.com/port", tags: ["契约"]
        )) else {
            return XCTFail("经端口的首次收录必须是 created")
        }

        let found = port.find("example.com/port")
        XCTAssertEqual(found?.title, "端口文章")

        XCTAssertTrue(try port.update(
            canonicalKey: "example.com/port",
            applying: ItemChange(title: "端口文章（改）")
        ))

        port.mark("example.com/port", .favorite(true))
        port.mark("example.com/port", .read)

        let snapshot = port.snapshot()
        XCTAssertEqual(snapshot.entries.count, 1)
        XCTAssertEqual(snapshot.entries.first?.title, "端口文章（改）")
        XCTAssertEqual(snapshot.marks["example.com/port"]?.favorite, true)
        XCTAssertNotNil(snapshot.marks["example.com/port"]?.readAt)
    }

    /// 弱挂载经端口同样成立：mark 一个没有条目的 key 不报错、可读回（BR2.1）。
    func testWeakMountingWorksThroughPort() {
        let port: any LibraryCorePort = ItemStore(inMemory: true)

        port.mark("ghost.example.com/x", .status(.wantToTry))

        XCTAssertEqual(port.snapshot().marks["ghost.example.com/x"]?.status, .wantToTry)
        XCTAssertEqual(port.snapshot().entries.count, 0)
    }

    /// 契约 C2 接缝（U2 已落地定稿）：u2 的 CaptureService 是唯一实现方，
    /// u1 数据面（WikiLibrary）永不实现收录编排——端口职责分离的运行期证明。
    /// 【文件树契约升级】原 v0.1 ItemStore 断言升级为 WikiLibrary 断言。
    func testCaptureSubmittingSeamHandoff() {
        // 编译期存在性证明：WikiCaptureService 经元类型可被判为该协议（实现已就位）
        XCTAssertTrue(
            WikiCaptureService.self is any WikiCaptureSubmitting.Type,
            "u2-capture-core 已落地 WikiCaptureService 实现"
        )

        XCTAssertFalse(
            WikiLibrary.self is any WikiCaptureSubmitting.Type,
            "WikiLibrary 只提供数据面，收录编排归 WikiCaptureService"
        )
    }
}
