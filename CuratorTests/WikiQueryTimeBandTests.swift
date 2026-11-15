@testable import Curator
import XCTest

// MARK: - 中栏时间分节：今天 / 昨天 / 过去 7 天 / 过去 30 天 / 今年按月 / 往年按年

/// 锁死分节口径（备忘录同款）：按日历日比较、区间左闭、节序由近到远、节内保序、
/// 空节省略、未来日期归「今天」；与周起始日无关。
final class WikiQueryTimeBandTests: XCTestCase {
    /// 固定日历：公历、UTC——结果不随运行机器的地区设置漂移
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-11-15 12:00 UTC
    private var now: Date {
        date(2026, 11, 15, hour: 12)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func makeItem(_ id: String, created: Date) -> WikiItem {
        WikiItem(id: id, title: id, url: nil, type: .product, created: created, path: "开发/\(id).md")
    }

    private func bands(_ items: [WikiItem]) -> [(String, [String])] {
        WikiQuery.timeBands(items, now: now, calendar: calendar)
            .map { ($0.band.title, $0.items.map(\.id)) }
    }

    func testRelativeBandsThenMonthsThenYearsInRecencyOrder() {
        let items = [
            makeItem("往年", created: date(2025, 12, 31)),
            makeItem("十月", created: date(2026, 10, 1)),
            makeItem("今天", created: date(2026, 11, 15, hour: 9)),
            makeItem("前30", created: date(2026, 10, 20)),
            makeItem("昨天", created: date(2026, 11, 14, hour: 23)),
            makeItem("前7", created: date(2026, 11, 8)), // 今天 −7 天 00:00，区间起点（闭）
            makeItem("一月", created: date(2026, 1, 3)),
        ]
        XCTAssertEqual(bands(items).map(\.0), ["今天", "昨天", "过去 7 天", "过去 30 天", "10月", "1月", "2025年"])
        XCTAssertEqual(bands(items).map(\.1), [["今天"], ["昨天"], ["前7"], ["前30"], ["十月"], ["一月"], ["往年"]])
    }

    func testBoundariesAreCalendarDaysAndLowerBoundInclusive() {
        let items = [
            makeItem("今天零点", created: date(2026, 11, 15)),
            makeItem("昨天零点", created: date(2026, 11, 14)),
            makeItem("七天前前一秒", created: date(2026, 11, 8).addingTimeInterval(-1)), // 落入过去 30 天
            makeItem("三十天前前一秒", created: date(2026, 10, 16).addingTimeInterval(-1)), // 落入 10 月
        ]
        let result = bands(items)
        XCTAssertEqual(result.map(\.0), ["今天", "昨天", "过去 30 天", "10月"])
        XCTAssertEqual(result.map(\.1), [["今天零点"], ["昨天零点"], ["七天前前一秒"], ["三十天前前一秒"]])
    }

    func testKeepsInputOrderWithinBandAndFutureFallsToToday() {
        let items = [
            makeItem("今B", created: date(2026, 11, 15, hour: 1)),
            makeItem("未来", created: date(2026, 12, 25)),
            makeItem("今A", created: date(2026, 11, 15, hour: 11)),
        ]
        XCTAssertEqual(bands(items).map(\.1), [["今B", "未来", "今A"]], "节内保持输入顺序（搜索时是分数序）")
    }

    func testEmptyBandsAreOmitted() {
        XCTAssertTrue(bands([]).isEmpty)
        XCTAssertEqual(bands([makeItem("早", created: date(2024, 6, 1))]).map(\.0), ["2024年"])
    }
}
