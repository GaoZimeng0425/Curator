@testable import Curator
import XCTest

// MARK: - URLFixup 契约：http(s) 原样、裸域名补 https、其余按名称手录

//
// 误判优于静默丢弃，但显式覆盖边界：路径/查询/锚点、多级子域、IP 不补。

final class URLFixupTests: XCTestCase {
    func testHttpURLsPassThrough() {
        XCTAssertEqual(URLFixup.httpsURL(from: "https://github.com/a/b")?.absoluteString, "https://github.com/a/b")
        XCTAssertEqual(URLFixup.httpsURL(from: "http://example.com")?.absoluteString, "http://example.com")
        XCTAssertEqual(URLFixup.httpsURL(from: "  https://example.com/x  ")?.absoluteString, "https://example.com/x")
    }

    func testBareDomainGetsHttps() {
        XCTAssertEqual(URLFixup.httpsURL(from: "github.com")?.absoluteString, "https://github.com")
        XCTAssertEqual(URLFixup.httpsURL(from: "github.com/modelflare-ai/AnyModelBot")?.absoluteString,
                       "https://github.com/modelflare-ai/AnyModelBot")
        XCTAssertEqual(URLFixup.httpsURL(from: "sub.example.co.uk/path/to?q=1#frag")?.absoluteString,
                       "https://sub.example.co.uk/path/to?q=1#frag")
        XCTAssertEqual(URLFixup.httpsURL(from: "EXAMPLE.COM/Path")?.absoluteString,
                       "https://EXAMPLE.COM/Path")
    }

    func testNonURLsReturnNil() {
        XCTAssertNil(URLFixup.httpsURL(from: ""))
        XCTAssertNil(URLFixup.httpsURL(from: "0c-ime")) // 无点，纯名称
        XCTAssertNil(URLFixup.httpsURL(from: "swift build"))
        XCTAssertNil(URLFixup.httpsURL(from: "foo bar"))
        XCTAssertNil(URLFixup.httpsURL(from: "ftp://example.com")) // 非 http(s)
        XCTAssertNil(URLFixup.httpsURL(from: "192.168.1.1:8080")) // 含端口，不补
        XCTAssertNil(URLFixup.httpsURL(from: "-bad-.com"))
    }

    func testFileLikeNamesAreAcceptedKnowingly() {
        // 有意接受：readme.md 形如裸域名；误收进库代价可见可删
        XCTAssertNotNil(URLFixup.httpsURL(from: "readme.md"))
    }
}
