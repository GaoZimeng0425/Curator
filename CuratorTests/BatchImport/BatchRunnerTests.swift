@testable import Curator
import XCTest

// MARK: - 批量作业队列（有限并发 / 可停止 / 进度计数）

@MainActor
final class BatchRunnerTests: XCTestCase {
    private var runner: BatchRunner!

    override func setUpWithError() throws {
        runner = BatchRunner()
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func captureJobs(_ count: Int) -> [BatchJob] {
        (0 ..< count).map {
            .capture(ImportCandidate(id: "\($0)", title: "t\($0)", url: "https://example.com/\($0)", sourceTag: "稍后再看"))
        }
    }

    func testRunProcessesEveryJobAndCountsEachOutcome() async {
        let jobs = captureJobs(9) + [.recollect(id: "r1", title: "r1")]
        runner.run(jobs, concurrency: 2) { job in
            switch job {
            case let .capture(candidate): Int(candidate.id)! % 3 == 0 ? .succeeded : .skipped
            case .recollect: .failed("页面拒绝")
            }
        }

        await waitUntil { self.runner.phase == .finished }

        let progress = runner.progress
        XCTAssertEqual(progress.total, 10)
        XCTAssertEqual(progress.done, 10, "在途作业收尾后一件不少")
        XCTAssertEqual(progress.succeeded, 3, "编号 0 / 3 / 6 三件成功")
        XCTAssertEqual(progress.skipped, 6)
        XCTAssertEqual(progress.failed, 1)
        XCTAssertEqual(progress.failures, ["页面拒绝"])
    }

    func testCancelStopsFeedingNewJobsButDrainsInFlightOnes() async {
        let started = Date()
        runner.run(captureJobs(400), concurrency: 2) { _ in
            try? await Task.sleep(for: .milliseconds(20))
            return Task.isCancelled ? .skipped : .succeeded
        }
        try? await Task.sleep(for: .milliseconds(150))
        runner.cancel()

        await waitUntil { self.runner.phase == .cancelled }
        let progress = runner.progress
        XCTAssertLessThan(progress.done, 400, "停止后不该把剩下的全跑完")
        XCTAssertEqual(progress.done, progress.succeeded + progress.skipped + progress.failed, "跑过的每件都有归处")
        XCTAssertLessThan(Date().timeIntervalSince(started), 4, "停止后很快收尾，不会陪着剩余作业跑完")
    }

    func testConcurrencyIsCapped() async {
        let gauge = Gauge()
        runner.run(captureJobs(24), concurrency: 3) { _ in
            gauge.inFlight += 1
            gauge.peak = max(gauge.peak, gauge.inFlight)
            try? await Task.sleep(for: .milliseconds(15))
            gauge.inFlight -= 1
            return .succeeded
        }

        await waitUntil { self.runner.phase == .finished }

        XCTAssertEqual(runner.progress.done, 24)
        XCTAssertEqual(gauge.peak, 3, "同时在跑的作业不超过并发上限")
    }

    func testRunningANewBatchResetsProgress() async {
        runner.run(captureJobs(3)) { _ in .failed("x") }
        await waitUntil { self.runner.phase == .finished }
        XCTAssertEqual(runner.progress.failed, 3)

        runner.run(captureJobs(2)) { _ in .succeeded }
        XCTAssertEqual(runner.phase, .running, "调用后立刻就是运行态，不等异步任务起跑")
        XCTAssertEqual(runner.progress, BatchRunner.Progress(total: 2), "新一轮从头计数，不累加上一轮")
        await waitUntil { self.runner.phase == .finished }
        XCTAssertEqual(runner.progress.succeeded, 2)
        XCTAssertEqual(runner.progress.failed, 0)
    }

    func testNewRunSupersedesAnOldOneThatIsStillDraining() async {
        // 上一轮还在收尾就开新一轮：旧任务的结果与「已取消」终态都不许落到新一轮头上
        runner.run(captureJobs(400), concurrency: 2) { _ in
            try? await Task.sleep(for: .milliseconds(20))
            return .succeeded
        }
        try? await Task.sleep(for: .milliseconds(60))
        runner.run(captureJobs(3)) { _ in .succeeded }

        await waitUntil { self.runner.phase == .finished }
        try? await Task.sleep(for: .milliseconds(120))

        XCTAssertEqual(runner.phase, .finished, "旧任务收尾不会把新一轮改写成「已取消」")
        XCTAssertEqual(runner.progress, BatchRunner.Progress(total: 3, done: 3, succeeded: 3), "只计新一轮的三件")
    }

    func testFailuresListIsCapped() async {
        runner.run(captureJobs(60), concurrency: 4) { _ in .failed("原因") }

        await waitUntil { self.runner.phase == .finished }

        XCTAssertEqual(runner.progress.failed, 60, "计数一条不少")
        XCTAssertEqual(runner.progress.failures.count, BatchRunner.maxRecordedFailures, "明细只留前若干条")
    }

    func testEmptyBatchFinishesImmediately() async {
        runner.run([], concurrency: 3) { _ in .succeeded }

        await waitUntil { self.runner.phase == .finished }

        XCTAssertEqual(runner.progress, BatchRunner.Progress())
        XCTAssertFalse(runner.isRunning)
    }

    // MARK: 收尾回调

    /// 跑完：completion 只在收尾时回调一次，拿到的是最终进度（与 runner 上留着的那份逐字段一致）。
    func testCompletionIsCalledOnceWithFinalProgressWhenFinished() async {
        let log = CompletionLog()
        let jobs = captureJobs(4) + [.recollect(id: "r1", title: "r1"), .recollect(id: "r2", title: "r2")]
        runner.run(jobs, concurrency: 2) { job in
            switch job {
            case .capture: .succeeded
            case let .recollect(id, _): id == "r1" ? .skipped : .failed("页面拒绝")
            }
        } completion: { progress in
            log.progress.append(progress)
        }

        await waitUntil { self.runner.phase == .finished }

        XCTAssertEqual(log.progress.count, 1, "收尾时只回调一次")
        let expected = BatchRunner.Progress(total: 6, done: 6, succeeded: 4, skipped: 1, failed: 1, failures: ["页面拒绝"])
        XCTAssertEqual(log.progress.first, expected, "回调拿到的是最终进度：三态都计了数")
        XCTAssertEqual(log.progress.first, runner.progress, "与 runner 上留着的那份是同一份进度")
    }

    /// 被停止：在途的几件收尾后同样只回调一次，拿到的是停止那一刻的进度——总数还是整批的件数，
    /// 跑过的每件都有归处，没跑的不计入。
    func testCompletionIsCalledOnceWithFinalProgressWhenCancelled() async {
        let log = CompletionLog()
        runner.run(captureJobs(400), concurrency: 2) { _ in
            try? await Task.sleep(for: .milliseconds(20))
            return Task.isCancelled ? .skipped : .succeeded
        } completion: { progress in
            log.progress.append(progress)
        }
        // 等真有作业跑完再停：此刻并发额度是满的，在途的几件要照常收尾并计入进度
        await waitUntil { self.runner.progress.done >= 1 }
        runner.cancel()

        // cancel() 同步就把 phase 置成「已取消」，但那只是「不再补新作业」：在途的几件还在收尾，
        // 回调要等它们都落地才来——所以等回调本身，不能等 phase
        XCTAssertEqual(runner.phase, .cancelled, "停止后立刻就是「已取消」，不等在途作业")
        await waitUntil { !log.progress.isEmpty }

        XCTAssertEqual(log.progress.count, 1, "被停止的那一轮同样只回调一次")
        let progress = log.progress.first
        XCTAssertEqual(runner.phase, .cancelled, "收尾回调后仍是「已取消」终态")
        XCTAssertEqual(progress, runner.progress, "回调拿到的是收尾时的最终进度")
        XCTAssertEqual(progress?.total, 400, "总数还是整批的件数")
        XCTAssertGreaterThan(progress?.done ?? 0, 0, "停之前跑完的那几件要计入")
        XCTAssertLessThan(progress?.done ?? 400, 400, "停止后不该把剩下的全跑完")
        let accounted = (progress?.succeeded ?? 0) + (progress?.skipped ?? 0) + (progress?.failed ?? 0)
        XCTAssertEqual(progress?.done, accounted, "跑过的每件都有归处")
    }

    /// 被新一轮顶替的那一轮：它的收尾不许回调——否则界面上新一轮的进度会被旧一轮的结果冲掉。
    func testSupersededRunNeverCallsItsCompletion() async {
        let old = CompletionLog()
        let current = CompletionLog()
        runner.run(captureJobs(400), concurrency: 2) { _ in
            try? await Task.sleep(for: .milliseconds(20))
            return .succeeded
        } completion: { progress in
            old.progress.append(progress)
        }
        try? await Task.sleep(for: .milliseconds(60))
        runner.run(captureJobs(3)) { _ in .succeeded } completion: { progress in
            current.progress.append(progress)
        }

        await waitUntil { self.runner.phase == .finished }
        // 旧任务余下的在途作业最多再跑 20ms：给够时间，让它「要是会回调早就回调了」
        try? await Task.sleep(for: .milliseconds(120))

        XCTAssertTrue(old.progress.isEmpty, "被顶替的那一轮不回调")
        XCTAssertEqual(current.progress, [BatchRunner.Progress(total: 3, done: 3, succeeded: 3)], "只回调新一轮，且只一次")
    }
}

/// 并发峰值计数（引用类型：闭包里改的就是同一份）
@MainActor
private final class Gauge {
    var inFlight = 0
    var peak = 0
}

/// 收尾回调的记录（引用类型：闭包里改的就是同一份）
@MainActor
private final class CompletionLog {
    var progress: [BatchRunner.Progress] = []
}
