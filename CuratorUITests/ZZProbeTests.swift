import XCTest

/// 临时探针（不进基线）：dump 主场景全部 button 的 id/label/frame，定位 audit 未过项。
final class ZZProbeTests: XCTestCase {
    func testDumpButtons() {
        let app = XCUIApplication()
        app.launchArguments = ["--curator-gallery-audit"]
        app.launch()
        _ = app.windows.firstMatch.waitForExistence(timeout: 15)
        let card = app.descendants(matching: .any)["gallery-item-card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        for control in app.descendants(matching: .button).allElementsBoundByIndex {
            print("PROBE|button|id=\(control.identifier)|label=\(control.label)|frame=\(control.frame)")
        }
        for control in app.descendants(matching: .textField).allElementsBoundByIndex {
            print("PROBE|textField|id=\(control.identifier)|label=\(control.label)|frame=\(control.frame)")
        }
    }
}
