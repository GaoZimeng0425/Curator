@testable import Curator
import XCTest

// MARK: - `Curator --mcp` 转发端：应用不在 → 如实「不可用」，绝不自己读写

final class WikiMCPForwarderTests: XCTestCase {
    private var baseDir: URL!

    override func setUpWithError() throws {
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-forwarder-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: baseDir)
    }

    func testMissingChannelFileMeansAppUnavailable() {
        let store = ChannelDirectoryStore(baseURL: baseDir)
        XCTAssertEqual(WikiMCPForwarder.forward("{}", store: store), .appUnavailable)
    }

    func testDeadPidMeansAppUnavailable() throws {
        let store = ChannelDirectoryStore(baseURL: baseDir)
        // pid_max 之上的进程号不可能存活：stale 目录（应用崩溃没删文件）按未运行处理
        try store.write(ChannelDirectory(port: 1, token: "t", pid: 99_999_999))
        XCTAssertEqual(WikiMCPForwarder.forward("{}", store: store), .appUnavailable)
    }

    func testLivenessProbe() {
        XCTAssertTrue(WikiMCPForwarder.isAlive(pid: Int(ProcessInfo.processInfo.processIdentifier)))
        XCTAssertFalse(WikiMCPForwarder.isAlive(pid: 0))
    }
}
