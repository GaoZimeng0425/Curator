@testable import Curator
import XCTest

// MARK: - Design.Density：设置持久化值的契约（v7 §5.1 密度可配）

final class DesignDensityTests: XCTestCase {
    func testResolve_knownValues_roundTrip() {
        XCTAssertEqual(Design.Density.resolve("compact"), .compact)
        XCTAssertEqual(Design.Density.resolve("regular"), .regular)
    }

    func testResolve_invalidOrMissing_fallsBackToRegular() {
        XCTAssertEqual(Design.Density.resolve(nil), .regular)
        XCTAssertEqual(Design.Density.resolve(""), .regular)
        XCTAssertEqual(Design.Density.resolve("COMPACT"), .regular) // 大小写敏感，非法回退
        XCTAssertEqual(Design.Density.resolve("dense"), .regular)
    }

    func testCompact_isTighterThanRegular() {
        XCTAssertLessThan(Design.Density.compact.listRowVerticalPadding, Design.Density.regular.listRowVerticalPadding)
        XCTAssertLessThan(Design.Density.compact.listRowMinHeight, Design.Density.regular.listRowMinHeight)
        XCTAssertLessThan(Design.Density.compact.sidebarRowVerticalPadding, Design.Density.regular.sidebarRowVerticalPadding)
    }

    func testDensityTitles_forSettingsPicker() {
        XCTAssertEqual(Design.Density.compact.title, "紧凑")
        XCTAssertEqual(Design.Density.regular.title, "常规")
    }
}
