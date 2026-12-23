@testable import Curator
import XCTest

// MARK: - 子进程命令面：真起进程跑 /bin 下的 echo / sh / sleep（任何机器都有，不联网）

final class CommandRunnerTests: XCTestCase {
    private let runner = ProcessCommandRunner()

    func testCapturesStdoutAndExitCode() async throws {
        let result = try await runner.run(CommandSpec(executable: "/bin/echo", arguments: ["hello"], timeout: 10))
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.stdout, "hello\n")
        XCTAssertEqual(result.exitCode, 0)
    }

    func testReportsNonZeroExitAndStderr() async throws {
        let result = try await runner.run(
            CommandSpec(executable: "/bin/sh", arguments: ["-c", "echo oops 1>&2; exit 3"], timeout: 10)
        )
        XCTAssertFalse(result.isSuccess)
        XCTAssertEqual(result.exitCode, 3)
        XCTAssertEqual(result.stderr, "oops\n")
        XCTAssertEqual(result.failureDescription, "oops")
    }

    /// 到时限必须杀掉进程并如实报告——不能让一条卡住的命令拖住同步
    func testTimeoutKillsTheProcess() async throws {
        let started = Date()
        let result = try await runner.run(CommandSpec(executable: "/bin/sleep", arguments: ["5"], timeout: 0.3))
        XCTAssertTrue(result.timedOut)
        XCTAssertFalse(result.isSuccess)
        XCTAssertLessThan(Date().timeIntervalSince(started), 4, "杀掉后立刻返回，不等 sleep 跑完")
    }

    func testRunsInWorkingDirectoryWithExtraEnvironment() async throws {
        let result = try await runner.run(
            CommandSpec(
                executable: "/bin/sh",
                arguments: ["-c", "pwd; echo $CURATOR_PROBE"],
                currentDirectory: URL(fileURLWithPath: "/"),
                environment: ["CURATOR_PROBE": "on"],
                timeout: 10
            )
        )
        XCTAssertEqual(result.stdout, "/\non\n")
    }

    /// 大量输出不能把管道写满卡死：两路输出都是边跑边读的
    func testLargeOutputDoesNotDeadlock() async throws {
        let script = "i=0; while [ $i -lt 4000 ]; do echo 'stdout line that is long enough to matter'; echo 'stderr line' 1>&2; i=$((i+1)); done"
        let result = try await runner.run(
            CommandSpec(executable: "/bin/sh", arguments: ["-c", script], timeout: 20)
        )
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.stdout.split(separator: "\n").count, 4000)
        XCTAssertEqual(result.stderr.split(separator: "\n").count, 4000)
    }
}
