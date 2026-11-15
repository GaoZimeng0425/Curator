import Darwin
import Foundation

// MARK: - `Curator --mcp` 转发端（stdio → 运行中应用的本地通道 POST /mcp）

//
// MCP 客户端经 stdio 拉起的必然是一个独立进程，它与界面进程不共享内存；
// 所以这里只做接线：读 channel.json（端口 + 主 token + pid，0600）找到运行中的应用，
// 把每条 JSON-RPC 原样交给应用内的 WikiMCPServer 处理，再把结果原样写回。
// 端点文件读应用自有目录那份（App Group 容器在自签下主应用写不进，见 ChannelDirectoryStore.localBaseURL）。
// 与 Pulse 的 pulse-mcp → CleanIPCService 同一模式。

nonisolated enum WikiMCPForwarder {
    enum Outcome: Equatable {
        /// 应用已处理：有响应体则写回；nil = 通知类消息，无回包
        case reply(String?)
        /// 应用未运行或通道不可达：交本地「不可用」实例应答
        case appUnavailable
    }

    /// 单条请求上限：create 会现场抓网页元数据，留足余量
    static let requestTimeout: TimeInterval = 120

    static func forward(
        _ line: String,
        store: ChannelDirectoryStore = ChannelDirectoryStore(baseURL: ChannelDirectoryStore.localBaseURL())
    ) -> Outcome {
        guard let directory = store.read(),
              isAlive(pid: directory.pid),
              let url = URL(string: "http://127.0.0.1:\(directory.port)/mcp")
        else {
            return .appUnavailable
        }
        var request = URLRequest(url: url, timeoutInterval: requestTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(directory.token, forHTTPHeaderField: "X-Curator-Token")
        request.httpBody = Data(line.utf8)
        return send(request)
    }

    /// 同步发送（stdin 循环本就逐行阻塞）：200 = 回包，204 = 通知无回包，其余一律当不可达
    private static func send(_ request: URLRequest) -> Outcome {
        let box = OutcomeBox()
        let semaphore = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode
            switch status {
            case 200:
                box.value = .reply(data.flatMap { String(bytes: $0, encoding: .utf8) })
            case 204:
                box.value = .reply(nil)
            default:
                box.value = .appUnavailable
            }
            semaphore.signal()
        }.resume()
        semaphore.wait()
        return box.value
    }

    /// pid 存活探测：kill(pid, 0) 成功或无权限（进程在但非本用户）都算活着
    static func isAlive(pid: Int) -> Bool {
        guard pid > 0 else { return false }
        return kill(pid_t(pid), 0) == 0 || errno == EPERM
    }
}

/// 跨线程回传单次结果：写在 URLSession 回调线程、读在 semaphore.wait() 之后（happens-before）。
private final nonisolated class OutcomeBox: @unchecked Sendable {
    var value: WikiMCPForwarder.Outcome = .appUnavailable
}
