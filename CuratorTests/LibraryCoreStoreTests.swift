@testable import Curator
import XCTest

// MARK: - 数据访问层（BR1.1 / BR1.4 / BR3.1 / 错误旁路日志 / inMemory 隔离）

/// 测试内注入的记录器探针：验证「日志是旁路留痕，不吞错」——错误照抛，留痕照记。
@MainActor private final class RecordingItemLog: ItemStoreLogging {
    private(set) var failures: [(operation: String, message: String)] = []

    func recordFailure(_ operation: String, error: any Error) {
        failures.append((operation, String(describing: error)))
    }
}

@MainActor final class LibraryCoreStoreTests: XCTestCase {
    private func makeStore(log: RecordingItemLog = RecordingItemLog()) -> ItemStore {
        ItemStore(inMemory: true, logger: log)
    }

    /// BR1.1 首收录：新 key 创建、可查、进快照
    func testFirstCaptureCreatesFindableItem() throws {
        let store = makeStore()
        let draft = ItemDraft(type: .article, title: "文章", url: "https://example.com/a", tags: ["AI"])

        guard case let .created(item) = try store.upsert(draft) else {
            return XCTFail("首次收录必须是 created")
        }
        XCTAssertEqual(item.canonicalKey, "example.com/a")
        XCTAssertEqual(store.find("example.com/a"), item)
        XCTAssertEqual(store.snapshot().entries.count, 1)
    }

    /// BR1.1 判重归并：同 canonicalKey（URL 变体）重收录不重复建——
    /// 只并集标签，内容字段不被收录重放冲掉（用户编辑安全）。
    func testReupsertSameCanonicalKeyMergesWithoutDuplicate() throws {
        let store = makeStore()
        _ = try store.upsert(ItemDraft(
            type: .article, title: "原标题", url: "https://example.com/a", tags: ["旧标签"]
        ))

        let replay = try store.upsert(ItemDraft(
            type: .article, title: "重放标题", url: "https://www.example.com/a/", tags: ["新标签"]
        ))

        guard case let .existing(item) = replay else {
            return XCTFail("同 key 重收录必须命中 existing，不新建")
        }
        XCTAssertEqual(store.snapshot().entries.count, 1)
        XCTAssertEqual(item.title, "原标题", "收录重放不得覆盖内容字段")
        XCTAssertEqual(Set(item.tags), ["旧标签", "新标签"], "tags 并集只增不减")
    }

    /// BR1.4 更新语义：内容字段显式传入才覆盖；tags 并集；不可变字段纹丝不动。
    func testUpdateAppliesExplicitFieldsAndKeepsIdentity() throws {
        let store = makeStore()
        let draft = ItemDraft(
            type: .techStack, title: "原名", purpose: "旧用途",
            url: nil, capturedAt: Date(timeIntervalSince1970: 50), tags: ["a"], origin: .manual
        )
        _ = try store.upsert(draft)
        let key = draft.canonicalKey

        let changed = try store.update(
            canonicalKey: key,
            applying: ItemChange(title: "新名", purpose: "新用途", appendTags: ["b"])
        )

        XCTAssertTrue(changed)
        let updated = try XCTUnwrap(store.find(key))
        XCTAssertEqual(updated.title, "新名")
        XCTAssertEqual(updated.purpose, "新用途")
        XCTAssertEqual(updated.tags, ["a", "b"], "并集保序只增不减")
        XCTAssertEqual(updated.capturedAt, Date(timeIntervalSince1970: 50))
        XCTAssertEqual(updated.origin, .manual)

        // 未携带字段保留原值；无实际变化时返回 false（调用方可省一次保存）
        XCTAssertFalse(try store.update(canonicalKey: key, applying: ItemChange()))
        XCTAssertEqual(updated.body, nil)

        // 不存在的 key 是错误而不是静默 no-op
        XCTAssertThrowsError(try store.update(canonicalKey: "ghost", applying: ItemChange(title: "x")))
    }

    /// 不可变字段忽略写入尝试：收录重放携带不同的 type/capturedAt/origin 也不动摇身份
    func testImmutableFieldsSurviveUpsertReplayWithDifferentIdentity() throws {
        let store = makeStore()
        _ = try store.upsert(ItemDraft(
            type: .article, title: "A", url: "https://example.com/x",
            capturedAt: Date(timeIntervalSince1970: 10), origin: .manual
        ))

        _ = try store.upsert(ItemDraft(
            type: .videoLink, title: "X", url: "https://example.com/x/",
            capturedAt: Date(timeIntervalSince1970: 9999), origin: .share
        ))

        let item = try XCTUnwrap(store.find("example.com/x"))
        XCTAssertEqual(item.type, .article)
        XCTAssertEqual(item.capturedAt, Date(timeIntervalSince1970: 10))
        XCTAssertEqual(item.origin, .manual)
    }

    /// BR3.1 预计算进持久层：含 body；更新正文后单条重算。
    func testSearchTextPrecomputedIncludingBodyAndRecomputedOnUpdate() throws {
        let store = makeStore()
        _ = try store.upsert(ItemDraft(
            type: .article, title: "标题", url: "https://example.com/a", body: "UniqueBodyToken"
        ))
        let item = try XCTUnwrap(store.find("example.com/a"))
        XCTAssertTrue(item.searchText.contains("uniquebodytoken"), "正文必须入索引（Q1=A）")
        XCTAssertTrue(item.searchText.contains("标题".lowercased()))

        _ = try store.update(canonicalKey: "example.com/a", applying: ItemChange(body: "FreshBodyToken"))
        XCTAssertTrue(item.searchText.contains("freshbodytoken"))
        XCTAssertFalse(item.searchText.contains("uniquebodytoken"), "重算而非追加")
    }

    /// 错误路径：字段级校验拒绝 → 无半成品条目 + 错误照抛 + 日志旁路留痕。
    func testValidationFailureThrowsFieldErrorAndLeavesTrace() {
        let log = RecordingItemLog()
        let store = makeStore(log: log)

        XCTAssertThrowsError(try store.upsert(ItemDraft(type: .article, title: "A", url: nil))) { error in
            guard case let LibraryCoreError.missingRequiredField(field) = error else {
                return XCTFail("必须是字段级错误，实际 \(error)")
            }
            XCTAssertEqual(field, "url")
        }
        XCTAssertTrue(store.snapshot().entries.isEmpty, "校验失败不得留下半成品")
        XCTAssertEqual(log.failures.count, 1, "错误旁路必须留痕（不吞错也不哑错）")
        XCTAssertTrue(log.failures[0].message.contains("url"))
    }

    /// 千条写入冒烟：upsert 循环建满千条且全部可查（NFR 容量下限）。
    func testThousandItemInsertSmoke() throws {
        let store = makeStore()
        for index in 0 ..< 1000 {
            _ = try store.upsert(ItemDraft(
                type: .product, title: "P\(index)", url: "https://example.com/p/\(index)"
            ))
        }
        XCTAssertEqual(store.snapshot().entries.count, 1000)
        XCTAssertNotNil(store.find("example.com/p/0"))
        XCTAssertNotNil(store.find("example.com/p/999"))
    }

    /// inMemory 隔离：两个 store 互不可见（零磁盘副作用由此形态保证）；marks 弱挂载可先于条目存在。
    func testInMemoryStoresAreIsolatedAndMarksMountWithoutItem() {
        let storeA = makeStore()
        let storeB = makeStore()

        storeA.mark("ghost-key", .favorite(true))
        storeA.mark("ghost-key", .read)

        XCTAssertTrue(storeB.snapshot().marks.isEmpty, "storeB 不得看见 storeA 的写入")
        XCTAssertEqual(storeA.snapshot().entries.count, 0)
        XCTAssertEqual(storeA.snapshot().marks["ghost-key"]?.favorite, true, "弱挂载：条目不存在也能写状态")
        XCTAssertNotNil(storeA.snapshot().marks["ghost-key"]?.readAt)

        // readAt 幂等：重复点开不重写时刻
        let firstRead = storeA.snapshot().marks["ghost-key"]?.readAt
        storeA.mark("ghost-key", .read)
        XCTAssertEqual(storeA.snapshot().marks["ghost-key"]?.readAt, firstRead)
    }
}
