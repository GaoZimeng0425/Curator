import Foundation

// MARK: - 子进程（GitHub 同步专用：App 里唯一起子进程的地方）

//
// 一条命令 = 一个 CommandSpec：可执行文件绝对路径、参数、工作目录、环境、时限。
// 时限到了先 TERM、3 秒后仍未退出再 KILL——一条卡住的 git 不能拖住同步，更不能拖住退出。
// nonisolated：纯进程 IO，不绑 actor（与 FileStore 同构）。

nonisolated struct CommandSpec: Sendable {
    var executable: String
    var arguments: [String]
    var currentDirectory: URL?
    /// 叠在最小环境（PATH / HOME / USER / LANG）之上
    var environment: [String: String]
    /// ≤ 0 = 不限时
    var timeout: TimeInterval

    init(
        executable: String,
        arguments: [String],
        currentDirectory: URL? = nil,
        environment: [String: String] = [:],
        timeout: TimeInterval = 0
    ) {
        self.executable = executable
        self.arguments = arguments
        self.currentDirectory = currentDirectory
        self.environment = environment
        self.timeout = timeout
    }
}

nonisolated struct CommandResult: Sendable, Equatable {
    var exitCode: Int32
    var stdout: String
    var stderr: String
    /// 是我们到时限杀掉的（此时 exitCode 是信号编号，不能当退出码看）
    var timedOut: Bool

    var isSuccess: Bool {
        exitCode == 0 && !timedOut
    }

    /// 报错用：stderr 优先、空则取 stdout；压成一行、截到 400 字
    var failureDescription: String {
        let text = stderr.isEmpty ? stdout : stderr
        let flat = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(flat.prefix(400))
    }
}

nonisolated protocol CommandRunning: Sendable {
    func run(_ spec: CommandSpec) async throws -> CommandResult
}

nonisolated struct ProcessCommandRunner: CommandRunning {
    func run(_ spec: CommandSpec) async throws -> CommandResult {
        // 阻塞等待放到协作池之外的任务里，不占主线程
        try await Task.detached(priority: .utility) {
            try Self.runBlocking(spec)
        }.value
    }

    /// GUI 进程的 PATH 很短：Homebrew 的 gh 要自己补进来
    static let baseEnvironment: [String: String] = [
        "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
        "HOME": NSHomeDirectory(),
        "USER": NSUserName(),
        "LANG": "en_US.UTF-8",
        "LC_ALL": "en_US.UTF-8",
    ]

    static func runBlocking(_ spec: CommandSpec) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: spec.executable)
        process.arguments = spec.arguments
        process.currentDirectoryURL = spec.currentDirectory
        process.environment = baseEnvironment.merging(spec.environment) { _, override in override }
        process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        try process.run()

        // 两路输出必须边跑边读：任一路把管道缓冲写满，进程就卡住不退
        let stdoutCollector = PipeCollector()
        let stderrCollector = PipeCollector()
        let stdoutHandle = stdoutPipe.fileHandleForReading
        let stderrHandle = stderrPipe.fileHandleForReading
        stdoutHandle.readabilityHandler = { stdoutCollector.append($0.availableData) }
        stderrHandle.readabilityHandler = { stderrCollector.append($0.availableData) }

        let deadline = spec.timeout > 0 ? Date().addingTimeInterval(spec.timeout) : nil
        var killDeadline: Date?
        while process.isRunning {
            if let deadline, Date() >= deadline {
                if killDeadline == nil {
                    process.terminate()
                    killDeadline = Date().addingTimeInterval(3)
                } else if let killDeadline, Date() >= killDeadline {
                    kill(process.processIdentifier, SIGKILL)
                }
            }
            Thread.sleep(forTimeInterval: 0.02)
        }

        stdoutHandle.readabilityHandler = nil
        stderrHandle.readabilityHandler = nil
        // 进程已退：把管道里还没送到的尾巴读干净
        stdoutCollector.append(stdoutHandle.readDataToEndOfFile())
        stderrCollector.append(stderrHandle.readDataToEndOfFile())

        return CommandResult(
            exitCode: process.terminationStatus,
            stdout: String(data: stdoutCollector.data, encoding: .utf8) ?? "",
            stderr: String(data: stderrCollector.data, encoding: .utf8) ?? "",
            timedOut: killDeadline != nil
        )
    }
}

/// 两路输出各自的累积器：readabilityHandler 在后台队列上回调，取值在进程退出之后
final nonisolated class PipeCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()

    func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        lock.lock()
        storage.append(chunk)
        lock.unlock()
    }

    var data: Data {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
