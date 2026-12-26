@testable import Curator
import XCTest

// MARK: - 重新收集的反馈（没抓到的归因 + 菜单里点完的提示）

@MainActor
final class RecollectFeedbackTests: XCTestCase {
    // MARK: 归因

    func testFailureNamesWhatTheFetchReported() {
        XCTAssertEqual(reason(MetadataFetchError.httpStatus(404)), .httpStatus(404))
        XCTAssertEqual(reason(URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(reason(URLError(.timedOut)), .timedOut)
        XCTAssertEqual(reason(URLError(.cannotFindHost)), .unreachable)
    }

    /// 网站没报错、或报的错说明不了问题：只说没认出正文，不编原因。
    func testFailureFallsBackToNoArticle() {
        XCTAssertEqual(reason(nil), .noArticle)
        XCTAssertEqual(reason(MetadataFetchError.bodyTooLarge(byteCap: 1)), .noArticle)
    }

    /// 提取关着时根本没去抓正文：不管网站报了什么，原因都是「关着」。
    func testTurnedOffExtractionWinsOverFetchErrors() {
        XCTAssertEqual(
            BodyFetchFailure(fetchError: URLError(.timedOut), extractionEnabled: false),
            .extractionDisabled
        )
    }

    /// 状态码要写出来，也要分得清是没了、不让看，还是网站自己坏了。
    func testHTTPExplanationsCarryTheCodeAndDiffer() {
        let codes = [404, 403, 429, 503, 418]
        let texts = codes.map { BodyFetchFailure.httpStatus($0).explanation }

        for (code, text) in zip(codes, texts) {
            XCTAssertTrue(text.contains("\(code)"), text)
        }
        XCTAssertEqual(Set(texts).count, codes.count)
    }

    // MARK: 提示

    func testMessageReportsSuccess() {
        let message = RecollectAction.message(for: .bodyFilled, title: "某文章", hadBody: false, status: nil)

        XCTAssertEqual(message?.style, .success)
        XCTAssertEqual(message?.text, "正文已补上：《某文章》")
    }

    func testMessageReportsFailureWithItsReason() {
        let message = RecollectAction.message(for: .bodyUnavailable, title: "某文章", hadBody: false, status: .failed(.httpStatus(403)))

        XCTAssertEqual(message?.style, .failure)
        XCTAssertEqual(message?.text, "没抓到正文：《某文章》")
        XCTAssertEqual(message?.detail, BodyFetchFailure.httpStatus(403).explanation)
    }

    /// 落盘失败时 recollect 抛错、没有结果：提示照样要出，说的是存不下来。
    func testMessageReportsSaveFailure() {
        let message = RecollectAction.message(for: nil, title: "某文章", hadBody: false, status: .failed(.saveFailed("磁盘满了")))

        XCTAssertEqual(message?.style, .failure)
        XCTAssertEqual(message?.detail, "正文没能存下来：磁盘满了")
    }

    /// 已有正文的没抓到：要说清原来的没动。
    func testFailureMessageSaysTheExistingBodyIsUntouched() {
        let message = RecollectAction.message(
            for: .bodyUnavailable, title: "某文章", hadBody: true, status: .failed(.offline)
        )

        XCTAssertEqual(message?.detail, "没有网络，连上后再试。原来的正文没动。")
    }

    /// 已经在抓的，先来的那次做完会提示；等点头的有弹窗。两种都不另出提示。
    func testNoMessageWhenAlreadyRunningOrAwaitingConfirmation() {
        for outcome in [RecollectOutcome.alreadyRunning, .awaitingConfirmation] {
            XCTAssertNil(RecollectAction.message(for: outcome, title: "某文章", hadBody: true, status: nil))
        }
    }

    // MARK: 替换前的弹窗

    func testReplacementDialogShowsBothLengthsAndWhatIsKept() {
        let item = WikiItem(
            id: "a1b2c3d4", title: "某项目", url: "https://example.com", type: .product,
            body: "一句话:摘要\n\n---\n\n## README\n\n旧"
        )
        let fetched = "## README\n\n新的说明"
        let merged = BodySource.merge(fetched, into: item.body) ?? ""

        XCTAssertEqual(
            BodyReplacementDialog.message(for: BodyReplacement(item: item, fetched: fetched, merged: merged)),
            "原来 12 字，新抓到 15 字。顶部的摘要、标签和笔记不动；换掉的原文不另存。"
        )
    }

    // MARK: 哪些条目有「重新收集」

    func testAvailableForEveryWebPageExceptBilibiliVideos() {
        XCTAssertTrue(RecollectAction.isAvailable(for: item(url: "https://example.com/a", body: "")))
        XCTAssertTrue(RecollectAction.isAvailable(for: item(url: "https://example.com/a", body: "已有正文")))
        XCTAssertFalse(RecollectAction.isAvailable(for: item(url: "https://www.bilibili.com/video/BV1GJ411x7h7", body: "")))
        XCTAssertFalse(RecollectAction.isAvailable(for: item(url: nil, body: "")))
    }

    private func item(url: String?, body: String) -> WikiItem {
        WikiItem(id: "a1b2c3d4", title: "标题", url: url, type: .article, body: body)
    }

    private func reason(_ error: (any Error)?) -> BodyFetchFailure {
        BodyFetchFailure(fetchError: error, extractionEnabled: true)
    }
}
