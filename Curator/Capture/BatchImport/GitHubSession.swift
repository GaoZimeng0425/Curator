import Foundation

// MARK: - GitHub 会话（本机的登录：问 gh 要令牌；带 Authorization 头的 GraphQL 传输）

// 为什么问 gh、不自己存令牌：gh 把令牌存在系统钥匙串里，Curator 直接去读会触发钥匙串授权弹窗；
// 让 gh 进程自己去拿不弹窗。Curator 不落盘令牌——每次同步现问一次，只放进这一次请求的头里。
// 所以这个目录依赖本机装了 gh 并且登录过；没装 / 没登录 / 过期都报成「没有可用的登录」，界面给一句话。
// 本层不发单测网络：令牌怎么拿、状态码怎么归类都是纯函数或回放可测的（GitHubStarsClientTests）。

nonisolated enum GitHubCLI {
    /// GUI 进程的 PATH 里没有 Homebrew：先按常见安装位置找，都没有再看 PATH 里的每一项
    static let candidatePaths = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]

    /// `gh auth token` 的标准输出就是令牌。退出码非零或没有输出 = 没登录
    static func authToken() async throws -> String {
        guard let executable = installedURL else {
            throw GitHubStarsError.notLoggedIn("没有安装 GitHub 命令行工具（gh）：用 brew install gh，登录后再同步")
        }
        return try await authToken(at: executable)
    }

    /// 跑 `<executable> auth token`。单测传一个会打印 / 会失败的小脚本，不碰真实的登录态
    static func authToken(at executable: URL) async throws -> String {
        let outcome = await Task.detached(priority: .userInitiated) {
            run(executable)
        }.value
        guard outcome.status == 0, !outcome.token.isEmpty else {
            throw GitHubStarsError.notLoggedIn("还没有登录 GitHub：在终端运行 gh auth login 后再同步")
        }
        return outcome.token
    }

    /// PATH 里第一项带 gh 的目录；没有 = nil
    nonisolated static func ghInSearchPath(_ path: String) -> String? {
        path.split(separator: ":").map(String.init)
            .map { $0 + "/gh" }
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// 本机装了的 gh 在哪：先看常见安装位置，再看 PATH 里的每一项；没有 = nil。
    /// GitHub 同步推送给 git 挂凭据助手时也问这里（LibraryGitRepo）
    static var installedURL: URL? {
        let all = candidatePaths + [ghInSearchPath(ProcessInfo.processInfo.environment["PATH"] ?? "")].compactMap(\.self)
        return all.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    /// 同步跑完子进程（很快），必须在主线程之外调用
    private nonisolated static func run(_ executable: URL) -> (status: Int32, token: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = ["auth", "token"]
        let output = Pipe()
        process.standardOutput = output
        // stderr 不读：没登录时 gh 在这里写一行说明，我们只认退出码
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return (-1, "")
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus,
            String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}

/// 生产传输：带 Authorization 头的 URLSession 请求；状态码在这里归类
@MainActor
final class GitHubSession: GitHubTransport {
    /// GitHub 的接口要求请求带 User-Agent，否则直接拒
    static let userAgent = "Curator"
    static let requestTimeoutSeconds: Double = 15

    private let session: URLSession

    init() {
        // 不带系统 cookie 存储：只认 Authorization 头
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: configuration)
    }

    func graphql(_ query: String, variables: [String: String], token: String) async throws -> Data {
        var request = URLRequest(url: GitHubStarsClient.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.requestTimeoutSeconds
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw GitHubStarsError.network("没有拿到 HTTP 响应")
            }
            if let failure = Self.classify(status: http.statusCode, body: data) {
                throw failure
            }
            return data
        } catch let error as GitHubStarsError {
            throw error
        } catch {
            throw GitHubStarsError.network(error.localizedDescription)
        }
    }

    /// 状态码归类（2xx 回 nil = 成功）：401 = 令牌失效；限流（403，errors 的 type 是 RATE_LIMITED）单列；
    /// 其余带接口在响应体里给的说明
    nonisolated static func classify(status: Int, body: Data) -> GitHubStarsError? {
        guard !(200 ..< 300).contains(status) else { return nil }
        if let errors = try? JSONDecoder().decode(GitHubStarsPage.self, from: body).errors, !errors.isEmpty {
            return GitHubStarsError.classify(errors: errors)
        }
        let message = (try? JSONDecoder().decode(GitHubMessageBody.self, from: body))?.message
        if status == 401 {
            return .notLoggedIn("GitHub 登录已失效：在终端重新运行 gh auth login")
        }
        return .api(message: message ?? "HTTP \(status)")
    }
}

// MARK: - REST（GitHub 同步接仓库时用：查账号、查 / 建私有仓库，见 GitHubRepoClient）

extension GitHubSession: GitHubRESTTransport {
    /// 回原始状态码与响应体（404「仓库不存在」之类由调用方分流）；只把「连不上 / 响应不是 HTTP」归成网络错误
    func send(_ request: GitHubRESTRequest, token: String) async throws -> (status: Int, body: Data) {
        var urlRequest = URLRequest(url: GitHubRepoClient.baseURL.appending(path: request.path))
        urlRequest.httpMethod = request.method
        urlRequest.timeoutInterval = Self.requestTimeoutSeconds
        urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        urlRequest.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        urlRequest.httpBody = request.body
        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw GitHubStarsError.network("没有拿到 HTTP 响应")
            }
            return (http.statusCode, data)
        } catch let error as GitHubStarsError {
            throw error
        } catch {
            throw GitHubStarsError.network(error.localizedDescription)
        }
    }
}
