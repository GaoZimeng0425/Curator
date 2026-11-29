import Foundation
import Observation

// MARK: - 批量作业队列（批量收录 / 重新收集共用：有限并发 + 可停止 + 进度计数）

//
// 只管「按顺序喂作业、限并发、能停、数进度」；一件作业具体做什么由调用方注入。
// 结果三态与业务无关，语义由调用方的模式给：收录 = 已收录 / 已在库 / 失败，
// 重新收集 = 已补正文 / 跳过 / 仍无正文。

nonisolated enum BatchJob: Equatable, Sendable {
    case capture(ImportCandidate)
    case recollect(id: String, title: String)
}

nonisolated enum BatchResult: Equatable, Sendable {
    case succeeded
    case skipped
    case failed(String)
}

@Observable
@MainActor
final class BatchRunner {
    struct Progress: Equatable {
        var total = 0
        var done = 0
        var succeeded = 0
        var skipped = 0
        var failed = 0
        /// 最早的前若干条失败原因（界面展示用，不无限攒）
        var failures: [String] = []
    }

    enum Phase: Equatable {
        case idle
        case running
        case finished
        case cancelled
    }

    /// 界面上最多列出的失败条数
    static let maxRecordedFailures = 20

    private(set) var phase: Phase = .idle
    private(set) var progress = Progress()
    @ObservationIgnored private var task: Task<Void, Never>?
    /// 当前这一轮的标识：上一轮被新一轮顶替后，它的收尾不许再改状态
    @ObservationIgnored private var runID = UUID()

    var isRunning: Bool {
        phase == .running
    }

    /// 跑一批作业。上一次还在跑就先停掉再从头计。
    /// completion：这一轮收尾（跑完或被停止）时回传最终进度；被新一轮顶替的那一轮不回调。
    func run(
        _ jobs: [BatchJob],
        concurrency: Int = 3,
        perform: @escaping @MainActor (BatchJob) async -> BatchResult,
        completion: @escaping @MainActor (Progress) -> Void = { _ in }
    ) {
        cancel()
        progress = Progress(total: jobs.count)
        // 运行态同步置位：调用后立刻就是 running，不赌 Task 什么时候起跑
        phase = .running
        let id = UUID()
        runID = id
        let limit = max(1, concurrency)
        task = Task { @MainActor [self] in
            await withTaskGroup(of: BatchResult.self) { group in
                var pending = jobs.makeIterator()
                var inFlight = 0
                // 先把并发额度填满，之后每完成一件补一件
                while inFlight < limit, let job = pending.next() {
                    group.addTask { await perform(job) }
                    inFlight += 1
                }
                // 停止 = 不再补新作业；在途的几件照常收尾并计入进度
                while let result = await group.next() {
                    // 期间开了新一轮：这一轮余下的结果不再计入，状态归新一轮
                    guard runID == id else { return }
                    inFlight -= 1
                    record(result)
                    if !Task.isCancelled, let job = pending.next() {
                        group.addTask { await perform(job) }
                        inFlight += 1
                    }
                }
            }
            guard runID == id else { return }
            phase = Task.isCancelled ? .cancelled : .finished
            completion(progress)
        }
    }

    /// 停止：不再补新作业，在途作业各自收尾。
    func cancel() {
        task?.cancel()
        task = nil
        if phase == .running {
            phase = .cancelled
        }
    }

    private func record(_ result: BatchResult) {
        progress.done += 1
        switch result {
        case .succeeded:
            progress.succeeded += 1
        case .skipped:
            progress.skipped += 1
        case let .failed(reason):
            progress.failed += 1
            if progress.failures.count < Self.maxRecordedFailures {
                progress.failures.append(reason)
            }
        }
    }
}
