@testable import Curator
import XCTest

// MARK: - 中栏时间分节：今天 / 本周 / 本月 / 更早

/// 锁死分节口径：区间左闭右开、节序固定、节内保序、空节省略、区间外（含未来）归「更早」。
final class WikiQueryTimeBandTests: XCTestCase {
    /// 固定日历：公历、周一为一周首日、UTC——结果不随运行机器的地区设置漂移
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-11-14 周六 12:00 UTC
    private var now: Date {
        date(2026, 11, 14, hour: 12)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func makeItem(_ id: String, created: Date) -> WikiItem {
        WikiItem(id: id, title: id, url: nil, type: .product, created: created, path: "开发/\(id).md")
    }

    private func bands(_ items: [WikiItem]) -> [(String, [String])] {
        WikiQuery.timeBands(items, now: now, calendar: calendar)
            .map { ($0.band.rawValue, $0.items.map(\.id)) }
    }

    func testClassifiesIntoFixedOrderAndKeepsInputOrderWithinBand() {
        let items = [
            makeItem("早1", created: date(2026, 10, 31)),
            makeItem("今1", created: date(2026, 11, 14, hour: 9)),
            makeItem("周1", created: date(2026, 11, 9)), // 本周一 00:00，区间起点（闭）
            makeItem("月1", created: date(2026, 11, 2)),
            makeItem("今2", created: date(2026, 11, 14)), // 今天 00:00，区间起点（闭）
        ]
        let result = bands(items)
        XCTAssertEqual(result.map(\.0), ["今天", "本周", "本月", "更早"])
        XCTAssertEqual(result.map(\.1), [["今1", "今2"], ["周1"], ["月1"], ["早1"]])
    }

    func testIntervalEndIsExclusiveAndFutureFallsToEarlier() {
        let items = [
            makeItem("下周一", created: date(2026, 11, 16)), // 本周终点（开）→ 仍在本月
            makeItem("下月", created: date(2026, 12, 1)), // 本月终点（开）→ 更早
        ]
        let result = bands(items)
        XCTAssertEqual(result.map(\.0), ["本月", "更早"])
        XCTAssertEqual(result.map(\.1), [["下周一"], ["下月"]])
    }

    func testEmptyBandsAreOmitted() {
        XCTAssertTrue(bands([]).isEmpty)
        let result = bands([makeItem("早", created: date(2025, 1, 1))])
        XCTAssertEqual(result.map(\.0), ["更早"])
    }
}
