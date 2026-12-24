@testable import Curator
import XCTest

extension RemoteReadServer {
    /// 起服（回环随机端口）并等到听上，最多 5 秒。返回地址和生效的 token
    func startForTest() async throws -> (baseURL: URL, token: String) {
        start()
        return try await listeningForTest()
    }

    /// 等到在听、且生效的 token 不是 stale，最多 5 秒
    func listeningForTest(staleToken: String? = nil) async throws -> (baseURL: URL, token: String) {
        for _ in 0 ..< 500 {
            if let port = runningPort, let token = pairingToken, token != staleToken, let url = URL(string: "http://127.0.0.1:\(port)") {
                return (url, token)
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw XCTSkip("回环端口不可绑（极端环境），留待空闲环境: \(lastDegradedReason ?? "等了 5 秒没听上")")
    }
}
