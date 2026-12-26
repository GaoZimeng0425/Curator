@testable import Curator
import XCTest

// MARK: - 提示条：正在做的转圈，做完报结果（2026-12-26 用户：「所有的请求, 都应该有 loading 状态」）

@MainActor
final class ToastCenterTests: XCTestCase {
    private struct Failure: Error {}

    private let loading = ToastCenter.Message(style: .loading, text: "正在收录…")
    private let result = ToastCenter.Message(style: .success, text: "收录成功")

    func testShowsLoadingOnlyWhileWorking() async {
        let toast = ToastCenter()

        await toast.whileLoading("正在收录…") {
            XCTAssertEqual(toast.current, loading)
        }

        XCTAssertNil(toast.current)
    }

    func testFailureAlsoStopsLoading() async {
        let toast = ToastCenter()

        do {
            try await toast.whileLoading("正在收录…") { throw Failure() }
            XCTFail("错误要照样抛出来")
        } catch {
            XCTAssertNil(toast.current)
        }
    }

    /// 两条一起收：先做完的那条报结果，结果收起后另一条接着转圈。
    func testLoadingComesBackAfterAnotherResultIsDismissed() async {
        let toast = ToastCenter()

        await toast.whileLoading("正在收录…") {
            toast.show(result)
            XCTAssertEqual(toast.current, result)
            toast.dismiss()
            XCTAssertEqual(toast.current, loading)
        }
    }

    /// 点掉转圈只是收起提示，做完照样报结果。
    func testDismissedLoadingStillReportsTheResult() async {
        let toast = ToastCenter()

        await toast.whileLoading("正在收录…") {
            toast.dismissByUser()
            XCTAssertNil(toast.current)
        }
        toast.show(result)

        XCTAssertEqual(toast.current, result)
    }
}
