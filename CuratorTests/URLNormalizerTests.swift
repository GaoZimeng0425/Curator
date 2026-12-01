@testable import Curator
import XCTest

// MARK: - URL 归一化

@MainActor final class URLNormalizerTests: XCTestCase {
    func testNormalize() {
        XCTAssertEqual(URLNormalizer.key("https://github.com/localsend/localsend"), "github.com/localsend/localsend")
        XCTAssertEqual(URLNormalizer.key("https://www.producthunt.com/products/dev-tv/"), "producthunt.com/products/dev-tv")
        XCTAssertEqual(URLNormalizer.key("http://GitHub.com/RustDesk/RustDesk.git"), "github.com/rustdesk/rustdesk")
        XCTAssertEqual(URLNormalizer.key("https://github.com/a/alpha/"), "github.com/a/alpha")
    }
}
