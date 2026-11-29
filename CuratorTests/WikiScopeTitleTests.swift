@testable import Curator
import XCTest

// MARK: - 范围展示名（窗口标题 / 中栏左缘范围名共用）

/// 锁死五种范围的展示名：目录只取最后一段（根目录与非法路径回落「根目录」），标签带 #。
final class WikiScopeTitleTests: XCTestCase {
    func testFixedScopesUsePlainNames() {
        XCTAssertEqual(WikiQuery.Scope.all.title, "全部")
        XCTAssertEqual(WikiQuery.Scope.starred.title, "星标")
        XCTAssertEqual(WikiQuery.Scope.inbox.title, "待整理")
    }

    func testDirectoryTitleIsLastPathSegment() {
        XCTAssertEqual(WikiQuery.Scope.directory("开发/工具").title, "工具")
        XCTAssertEqual(WikiQuery.Scope.directory("开发").title, "开发")
    }

    func testDirectoryTitleFallsBackForRootOrEmptySegment() {
        XCTAssertEqual(WikiQuery.Scope.directory("").title, "根目录")
        XCTAssertEqual(WikiQuery.Scope.directory("开发/").title, "开发")
    }

    func testTagTitleCarriesHashPrefix() {
        XCTAssertEqual(WikiQuery.Scope.tag("swift").title, "#swift")
        XCTAssertEqual(WikiQuery.Scope.source(.bilibili).title, "B 站")
        XCTAssertEqual(WikiQuery.Scope.source(.dia).title, "Dia")
    }
}
