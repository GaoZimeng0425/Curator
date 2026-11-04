@testable import Curator
import XCTest

// MARK: - 数据模型层（entities.md / BR1.2 / BR1.3 / BR3.1）

@MainActor final class LibraryCoreModelTests: XCTestCase {
    /// 五类枚举完备性：分区与筛选都依赖这个闭集，多一类少一类都是模型级破坏。
    func testItemTypeCoversExactlyFiveCategories() {
        XCTAssertEqual(ItemType.allCases.map(\.rawValue), [
            "product", "techStack", "designImage", "article", "videoLink",
        ])
    }

    /// BR1.3 类型必填矩阵——合法侧：五类各自的最小合法草稿都要能通过校验。
    func testRequiredFieldMatrixAcceptsMinimalLegalDraftPerType() {
        XCTAssertFalse(LibraryItemValidation.hasMissingRequiredFields(
            ItemDraft(type: .product, title: "P", url: "https://example.com/p")
        ))
        XCTAssertFalse(LibraryItemValidation.hasMissingRequiredFields(
            ItemDraft(type: .techStack, title: "T") // comboItems 允许空起步
        ))
        XCTAssertFalse(LibraryItemValidation.hasMissingRequiredFields(
            ItemDraft(type: .designImage, title: "D", imageFileRef: "img/1")
        ))
        XCTAssertFalse(LibraryItemValidation.hasMissingRequiredFields(
            ItemDraft(type: .article, title: "A", url: "https://example.com/a", body: "正文")
        ))
        XCTAssertFalse(LibraryItemValidation.hasMissingRequiredFields(
            ItemDraft(type: .videoLink, title: "V", url: "https://example.com/v")
        ))
    }

    /// BR1.3 非法侧：逐类缺必填字段都要被点名（字段级错误，调用方才能保留输入提示用户）。
    func testRequiredFieldMatrixRejectsDraftsMissingTypeSpecificFields() {
        XCTAssertEqual(
            LibraryItemValidation.missingRequiredFields(
                ItemDraft(type: .designImage, title: "D")
            ),
            ["imageFileRef"]
        )
        for type in [ItemType.product, .article, .videoLink] {
            XCTAssertEqual(
                LibraryItemValidation.missingRequiredFields(
                    ItemDraft(type: type, title: "X")
                ),
                ["url"]
            )
        }
        // title 对全部类型必填（entities 约束），techStack 缺它时最先暴露
        XCTAssertEqual(
            LibraryItemValidation.missingRequiredFields(
                ItemDraft(type: .techStack, title: " ")
            ),
            ["title"]
        )
        // url 只填空白与没填等价：边界收敛在写入前完成
        XCTAssertEqual(
            LibraryItemValidation.missingRequiredFields(
                ItemDraft(type: .article, title: "A", url: "  ")
            ),
            ["url"]
        )
    }

    /// BR1.2 + 不可变语义：key 推导确定性；内容更新动不了四个标识字段。
    func testCanonicalKeyDerivationAndImmutableIdentityFields() {
        // 有 URL：沿用 URLNormalizer 归并语义——同一条目的不同书写法归到同一 key
        let withSlash = ItemDraft(type: .article, title: "A", url: "https://Example.com/x/")
        let bare = ItemDraft(type: .article, title: "A", url: "http://www.example.com/x")
        XCTAssertEqual(withSlash.canonicalKey, bare.canonicalKey)
        XCTAssertEqual(withSlash.canonicalKey, "example.com/x")

        // 无 URL：类型前缀 + 标题规范化的确定性合成 key，同名重录才能判重
        let stackA = ItemDraft(type: .techStack, title: "Swift 全家桶")
        let stackB = ItemDraft(type: .techStack, title: "swift 全家桶 ")
        XCTAssertEqual(stackA.canonicalKey, stackB.canonicalKey)

        // 不可变字段：构造后内容更新（含标签并集）不得动摇身份
        let draft = ItemDraft(
            type: .article, title: "原标题", url: "https://example.com/a",
            capturedAt: Date(timeIntervalSince1970: 100), tags: ["旧标签"], origin: .report
        )
        let item = LibraryItem(draft: draft)
        _ = item.apply(ItemChange(title: "新标题", appendTags: ["新标签"]))
        XCTAssertEqual(item.canonicalKey, draft.canonicalKey)
        XCTAssertEqual(item.type, .article)
        XCTAssertEqual(item.capturedAt, Date(timeIntervalSince1970: 100))
        XCTAssertEqual(item.origin, .report)
    }

    /// UserMark 弱挂载：只按 canonicalKey 挂值字段，不存在任何指向条目对象的引用。
    func testUserMarkMountsWeaklyByCanonicalKeyOnly() {
        let mark = UserMark(canonicalKey: "example.com/ghost") // 目标条目可暂不存在
        XCTAssertEqual(mark.canonicalKey, "example.com/ghost")
        XCTAssertNil(mark.status)
        XCTAssertFalse(mark.favorite)
        XCTAssertNil(mark.readAt)

        mark.status = .inUse
        mark.favorite = true
        mark.readAt = .now
        XCTAssertEqual(mark.status, .inUse)
        XCTAssertTrue(mark.favorite)
        XCTAssertNotNil(mark.readAt)

        // 条目侧删除/不存在不影响 mark 独立存在（BR2.1 由字段形态保证）
        let unrelated = UserMark(canonicalKey: "not-an-item")
        XCTAssertNotEqual(unrelated.canonicalKey, mark.canonicalKey)
    }

    /// BR3.1 searchText 预计算：title + purpose + tags + url + body 小写拼接，
    /// 搜索是每按键路径，不能在查询时现场拼长文本。
    func testSearchTextPrecomputedFromAllIndexedFields() {
        let draft = ItemDraft(
            type: .article, title: "Swift 并发",
            purpose: "结构化并发入门", url: "https://example.com/swift",
            tags: ["并发", "Swift"], body: "Task Group 正文"
        )
        let item = LibraryItem(draft: draft)
        let expected = [
            "Swift 并发", "结构化并发入门", "并发 Swift",
            "https://example.com/swift", "Task Group 正文",
        ].joined(separator: "\n").lowercased()
        XCTAssertEqual(item.searchText, expected)
        // 更新正文后单条重算（不是追加，不是保留旧值）
        _ = item.apply(ItemChange(body: "Actor 正文"))
        XCTAssertTrue(item.searchText.contains("actor 正文"))
        XCTAssertFalse(item.searchText.contains("task group"))
    }
}
