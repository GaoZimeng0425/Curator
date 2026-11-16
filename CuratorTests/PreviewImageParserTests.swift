@testable import Curator
import XCTest

// MARK: - 网页预览图声明解析（网格卡片图源契约）

/// 口径：og:image:secure_url → og:image → twitter:image（property 或 name）；
/// 相对地址按页面解析；只认 http(s)；没有声明返回 nil。
final class PreviewImageParserTests: XCTestCase {
    private let page = URL(string: "https://example.com/blog/post")!

    func testPrefersSecureURLOverOGImage() {
        let head = """
        <head>
        <meta property="og:image" content="http://cdn.example.com/a.png">
        <meta property="og:image:secure_url" content="https://cdn.example.com/a.png">
        </head>
        """
        XCTAssertEqual(
            HeadMetadataParser.previewImageURL(in: head, page: page)?.absoluteString,
            "https://cdn.example.com/a.png"
        )
    }

    func testFallsBackToTwitterImageByName() {
        let head = #"<head><meta name="twitter:image" content="https://example.com/t.jpg"></head>"#
        XCTAssertEqual(
            HeadMetadataParser.previewImageURL(in: head, page: page)?.absoluteString,
            "https://example.com/t.jpg"
        )
    }

    func testResolvesRelativeURLAgainstPage() {
        let head = #"<head><meta content="/img/cover.png" property="og:image"></head>"#
        XCTAssertEqual(
            HeadMetadataParser.previewImageURL(in: head, page: page)?.absoluteString,
            "https://example.com/img/cover.png"
        )
    }

    func testDecodesHTMLEntitiesInURL() {
        let head = #"<head><meta property="og:image" content="https://example.com/i.png?a=1&amp;b=2"></head>"#
        XCTAssertEqual(
            HeadMetadataParser.previewImageURL(in: head, page: page)?.absoluteString,
            "https://example.com/i.png?a=1&b=2"
        )
    }

    func testRejectsNonHTTPSchemesAndFallsThrough() {
        let head = """
        <head>
        <meta property="og:image" content="data:image/png;base64,AAAA">
        <meta name="twitter:image" content="https://example.com/ok.png">
        </head>
        """
        XCTAssertEqual(
            HeadMetadataParser.previewImageURL(in: head, page: page)?.absoluteString,
            "https://example.com/ok.png"
        )
    }

    func testReturnsNilWithoutDeclaration() {
        let head = #"<head><title>无预览图</title><meta property="og:title" content="x"></head>"#
        XCTAssertNil(HeadMetadataParser.previewImageURL(in: head, page: page))
    }
}
