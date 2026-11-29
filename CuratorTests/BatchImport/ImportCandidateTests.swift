@testable import Curator
import XCTest

// MARK: - 批量收录候选条目（来源标签 / 可收录判定 / 收录载荷）

@MainActor
final class ImportCandidateTests: XCTestCase {
    func testOnlyHTTPLinksAreSupported() {
        XCTAssertTrue(ImportCandidateRules.isSupported("https://example.com/a"))
        XCTAssertTrue(ImportCandidateRules.isSupported("http://example.com:8080/a?b=c"))
        for url in ["file:///Users/me/a.html", "dia://start", "chrome://settings", "about:blank", "", "不是链接"] {
            XCTAssertFalse(ImportCandidateRules.isSupported(url), "不该成条目：\(url)")
        }
    }

    func testLibraryKeyMatchesWhatSubmitDerivesIDFrom() {
        let url = "https://www.Example.com/A/"

        XCTAssertEqual(
            ImportCandidateRules.libraryKey(for: url),
            WikiItem(id: "", title: "t", url: url, type: .article).canonicalKey,
            "「已在库」预判与 submit 的判重必须是同一把 key"
        )
    }

    func testPayloadCarriesSourceTagTitleAndSkipsBody() {
        let candidate = ImportCandidate(
            id: "x",
            title: "清单标题",
            url: "https://example.com/a",
            sourceTag: "Dia/Develop",
            cover: "https://example.com/cover.jpg"
        )

        let payload = ImportCandidateRules.payload(for: candidate)

        XCTAssertEqual(payload.source, .url)
        XCTAssertEqual(payload.value, "https://example.com/a")
        XCTAssertEqual(payload.tags, ["Dia/Develop"], "来源记在 tags（2026-11-27 用户裁决）")
        XCTAssertEqual(payload.title, "清单标题", "清单自带的标题显式传入：比抓取的新鲜")
        XCTAssertEqual(payload.cover, "https://example.com/cover.jpg")
        XCTAssertTrue(payload.skipBodyExtraction, "元数据模式：不抓正文")
        XCTAssertNil(payload.destDir, "落 _inbox，与现有通道一致")
    }

    func testSourceTagSpellings() {
        XCTAssertEqual(ImportSourceTag.diaProfile("Develop"), "Dia/Develop")
        XCTAssertEqual(ImportSourceTag.bookmark(path: ["Develop", "Quick Reference"]), "书签/Develop/Quick Reference")
        XCTAssertEqual(ImportSourceTag.bookmark(path: []), "书签")
        XCTAssertEqual(ImportSourceTag.bilibiliFolder("前端教程"), "B站收藏夹/前端教程")
        XCTAssertEqual(ImportSourceTag.watchLater, "稍后再看")
    }

    func testDefaultPayloadStillExtractsBody() {
        // 既有调用方不传 skipBodyExtraction：默认 false，行为零变化
        XCTAssertFalse(CapturePayload(source: .url, value: "https://example.com").skipBodyExtraction)
    }
}
