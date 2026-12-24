@testable import Curator
import Kingfisher
import XCTest

/// 图片加载状态的纯逻辑：失败分类、状态切换、封面占位尺寸
final class ImageLoadingTests: XCTestCase {
    private let url = URL(string: "https://img.invalid/a.png")!

    private func status(_ code: Int) throws -> KingfisherError {
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil))
        return .responseError(reason: .invalidHTTPStatusCode(response: response))
    }

    private func network(_ code: URLError.Code) -> KingfisherError {
        .responseError(reason: .URLSessionError(error: URLError(code)))
    }

    // MARK: 失败分类

    func testFailuresWorthRetrying() throws {
        for code in [URLError.notConnectedToInternet, .timedOut, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost] {
            XCTAssertEqual(ImagePhase.loading.afterFailure(network(code)), .failed, "\(code)")
        }
        for code in [408, 429, 500, 503] {
            XCTAssertEqual(try ImagePhase.loading.afterFailure(status(code)), .failed, "\(code)")
        }
    }

    func testBrokenAddressesAreNotWorthRetrying() throws {
        for code in [400, 401, 403, 404, 410] {
            XCTAssertEqual(try ImagePhase.loading.afterFailure(status(code)), .unavailable, "\(code)")
        }
        for code in [URLError.badURL, .unsupportedURL, .appTransportSecurityRequiresSecureConnection] {
            XCTAssertEqual(ImagePhase.loading.afterFailure(network(code)), .unavailable, "\(code)")
        }
        let undecodable = KingfisherError.processorError(
            reason: .processingFailed(processor: DefaultImageProcessor.default, item: .data(Data("<html>".utf8)))
        )
        XCTAssertEqual(ImagePhase.loading.afterFailure(undecodable), .unavailable, "取回来的不是图")
    }

    func testCancellingIsNotAFailure() {
        XCTAssertEqual(ImagePhase.loading.afterFailure(network(.cancelled)), .loading, "滑出屏幕被取消，回来接着转圈")
        XCTAssertEqual(
            ImagePhase.loading.afterFailure(KingfisherError.requestError(reason: .asyncTaskContextCancelled)),
            .loading
        )
    }

    // MARK: 状态切换

    func testReceivedPictureCarriesItsAspect() {
        XCTAssertEqual(ImagePhase.received(CGSize(width: 400, height: 200)), .loaded(aspect: 2))
        XCTAssertEqual(ImagePhase.received(CGSize(width: 400, height: 0)), .unavailable, "没有大小的画不出来")
    }

    func testLateFailureDoesNotTakeAwayAShownPicture() {
        XCTAssertEqual(ImagePhase.loaded(aspect: 2).afterFailure(network(.timedOut)), .loaded(aspect: 2))
    }

    func testRetryOnlyRestartsFailedPictures() {
        XCTAssertEqual(ImagePhase.failed.afterRetry, .loading)
        XCTAssertEqual(ImagePhase.loaded(aspect: 2).afterRetry, .loaded(aspect: 2))
        XCTAssertEqual(ImagePhase.unavailable.afterRetry, .unavailable)
    }

    // MARK: 封面占位

    func testCoverAspectPrefersThePictureThenTheRememberedOne() {
        XCTAssertEqual(CoverPlacement.aspect(phase: .loading, remembered: nil), 1.91, "没看过的按默认比例")
        XCTAssertEqual(CoverPlacement.aspect(phase: .loading, remembered: 0.5), 0.5, "看过的按记住的比例")
        XCTAssertEqual(CoverPlacement.aspect(phase: .failed, remembered: 0.5), 0.5, "失败时占位不变")
        XCTAssertEqual(CoverPlacement.aspect(phase: .loaded(aspect: 2), remembered: 0.5), 2, "出图后以图为准")
    }

    func testCoverWidthFollowsTheHeightCap() {
        XCTAssertEqual(CoverPlacement.maxWidth(aspect: 0.5), 150, "竖图封顶 300 高，宽只有 150，不撑满整行")
        XCTAssertEqual(CoverPlacement.maxWidth(aspect: 2), 600)
    }
}
