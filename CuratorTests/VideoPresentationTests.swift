@testable import Curator
import SwiftUI
import XCTest

// MARK: - 视频呈现契约（US5.1/US5.2；AC5.1.1-5.1.3 / AC5.2.1-5.2.2；FR5.3；评审 R-02/N-01/N-02）

//
// 值驱动纯函数用例，写而不跑（测试契约 custom：执行收口发布门 / 用户点名）。
// 图源变更重置语义（评审 N-02）的状态机：卡片 .onChange(previewSource) 把 imageLoaded
// 置回 false → 显隐判定落入下方矩阵的 imageLoaded=false 分支——矩阵即该转移的可测锚点
// （卡片视图本身不做单元断言，界面效果由检查点眼验）。

@MainActor final class VideoPresentationTests: XCTestCase {
    private func makeVideoItem(author: String? = nil, duration: Int? = nil) -> WikiItem {
        WikiItem(id: "a1b2c3d4", title: "【MV】合辑", type: .videoLink, author: author, duration: duration)
    }

    // MARK: DurationBadge.shouldShow 矩阵（PR5.1 / AC5.1.1 / AC5.1.2，评审 R-02 统一口径）

    func testShouldShow_LabelPresentAndImageLoaded_Shows() {
        XCTAssertTrue(DurationBadge.shouldShow(durationLabel: "40:12", imageLoaded: true))
    }

    func testShouldShow_LabelPresentButImageNotLoaded_Hides() {
        // 图未成功（占位 / 失败 / 图源刚变更被重置，N-02）→ 不显示，防角标悬挂
        XCTAssertFalse(DurationBadge.shouldShow(durationLabel: "40:12", imageLoaded: false))
    }

    func testShouldShow_LabelAbsentEvenImageLoaded_Hides() {
        XCTAssertFalse(DurationBadge.shouldShow(durationLabel: nil, imageLoaded: true))
    }

    func testShouldShow_LabelAbsentAndImageNotLoaded_Hides() {
        XCTAssertFalse(DurationBadge.shouldShow(durationLabel: nil, imageLoaded: false))
    }

    func testShouldShow_ZeroDurationFoldsIntoNilThenHides() {
        // 0 秒不猜时长：u1 已把 duration ≤0 折为 durationLabel=nil（0/负保护），
        // 本用例钉「折为 nil 后经矩阵自然隐藏」的端到端口径，不重复 u1 的格式表测试
        let item = makeVideoItem(duration: 0)
        XCTAssertNil(item.durationLabel)
        XCTAssertFalse(DurationBadge.shouldShow(durationLabel: item.durationLabel, imageLoaded: true))
    }

    // MARK: MetaSegment.metaSegments 四态（AC5.2.1 / PR5.4：段独立缺席独立隐藏）

    func testMetaSegments_BothAbsent_Empty() {
        XCTAssertEqual(MetaSegment.metaSegments(item: makeVideoItem()), [])
    }

    func testMetaSegments_AuthorOnly_SingleAuthorSegment() {
        XCTAssertEqual(MetaSegment.metaSegments(item: makeVideoItem(author: "冰封.虾子")), [.author("冰封.虾子")])
    }

    func testMetaSegments_DurationOnly_SingleDurationSegment() {
        XCTAssertEqual(MetaSegment.metaSegments(item: makeVideoItem(duration: 2412)), [.duration("40:12")])
    }

    func testMetaSegments_BothPresent_AuthorThenDuration() {
        // 线框 M3 段序：… · UP 主名 · 时长
        let item = makeVideoItem(author: "冰封.虾子", duration: 2412)
        XCTAssertEqual(MetaSegment.metaSegments(item: item), [.author("冰封.虾子"), .duration("40:12")])
    }

    func testMetaSegments_BlankAuthorTreatedAsAbsent() {
        // 空白串 author 与 nil 同义（与卡片 summary 的空白折空白口径一致），不渲染空段
        let item = makeVideoItem(author: "  ", duration: 2412)
        XCTAssertEqual(MetaSegment.metaSegments(item: item), [.duration("40:12")])
    }

    // MARK: Design token 存在性 / 值钉桩（AC5.1.3 / FR5.3：视图零魔法数）

    func testDurationBadgeMetrics_MatchRefinedMockup() {
        // 精化线框 M1 / design-system-mapping：胶囊半径 4、内边距 H6/V2、右下内缩 8
        XCTAssertEqual(Design.Radius.durationBadge, 4)
        XCTAssertEqual(Design.Metrics.durationBadgePaddingH, 6)
        XCTAssertEqual(Design.Metrics.durationBadgePaddingV, 2)
        XCTAssertEqual(Design.Metrics.durationBadgeInset, 8)
    }

    func testDurationBadgeStyleTokens_ExistForViewWiring() {
        // Color/Font 不暴露分量，运行期值断言不可靠：本用例钉「token 存在且可被呈现层引用」
        // （编译期事实 + 黑白不混淆的底线断言）；字号口径由 metaMono 与 detailMeta 同为
        // 12pt 的设计约束钉在 Design.swift 注释里，视图侧零魔法数由代码走查覆盖。
        XCTAssertNotEqual(Design.Palette.durationBadgeScrim, Design.Palette.durationBadgeForeground)
        _ = Design.Font.metaMono
        _ = Design.Font.cardMeta
    }
}
