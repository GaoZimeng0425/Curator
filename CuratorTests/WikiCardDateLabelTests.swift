@testable import Curator
import XCTest

// MARK: - 卡片底行时间（2026-11-26，requirements §5.0 P4）

/// 分节标题已给出日子，这里只补分节标题没说的那一截：今天 / 昨天 → 钟点；过去 7 天 → 星期；
/// 更早（含往年）→ 月日，年份由「2025年」这类分节标题给出。固定时区与「现在」，结果与运行机器无关。
final class WikiCardDateLabelTests: XCTestCase {
    private var calendar: Calendar!
    /// 2026-11-26（周四）15:00 UTC
    private var now: Date!

    override func setUp() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        self.calendar = calendar
        now = date(2026, 11, 26, 15, 0)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 9, _ minute: Int = 5) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func label(_ value: Date) -> String {
        WikiQuery.cardDateLabel(value, now: now, calendar: calendar)
    }

    func testTodayShowsClockTime() {
        XCTAssertEqual(label(date(2026, 11, 26, 14, 20)), "14:20")
        XCTAssertEqual(label(date(2026, 11, 26, 0, 0)), "00:00", "今天零点仍算今天")
    }

    func testYesterdayShowsClockTime() {
        XCTAssertEqual(label(date(2026, 11, 25, 9, 5)), "09:05")
    }

    func testPastWeekShowsWeekday() {
        XCTAssertEqual(label(date(2026, 11, 23)), "周一")
        XCTAssertEqual(label(date(2026, 11, 19)), "周四", "七天前那天仍在「过去 7 天」")
    }

    func testEarlierThisYearShowsMonthAndDay() {
        // 2026-11-26 升级契约：「11月3日」放不进 40pt 时间列，改数字写法
        XCTAssertEqual(label(date(2026, 11, 3)), "11/3")
        XCTAssertEqual(label(date(2026, 1, 1)), "1/1")
    }

    /// 2026-11-26 升级契约：往年原为「2025/11/03」，放不进时间列（用户报「看不到日期」），改为只给数字月日
    func testPreviousYearsShowMonthAndDayUnderYearBand() {
        XCTAssertEqual(label(date(2025, 11, 23)), "11/23")
    }

    func testFutureDateCountsAsToday() {
        XCTAssertEqual(label(date(2026, 11, 28, 8, 30)), "08:30", "时钟偏差 / 手填的未来日期按今天算，只显示钟点")
    }
}
