import AppKit
import Observation

// MARK: - 扩展配对状态面（u7 · 配对 Port 代码保留,设置区 UI 随裸骨架退役）

/// 配对状态面：host:port 展示、一键复制 `host:port:配对码` 单串、重置轮换。
/// 为什么 @Observable 而非直连 CaptureServer：通道目录不是可观察
/// 状态，配对码又需在重置后即刻刷新——一个只读快照 + revision 的薄模型。
/// （原设置页配对区 UI 已随裸骨架决议移除;模型与配对 Port 全保留,单测在案。）
@Observable
@MainActor
final class ExtensionPairingModel {
    private let server: CaptureServer
    private let pairStore: PairTokenStore
    /// 重置后自增——快照读取点统一带它，已渲染的配对区立即可观察地刷新。
    private var revision = 0

    init(server: CaptureServer, pairStore: PairTokenStore) {
        self.server = server
        self.pairStore = pairStore
    }

    /// 展示与复制共用的唯一取值点：hostPort nil = 通道未运行（配对不可用但不报错）。
    var snapshot: (hostPort: String?, code: String, pairingString: String) {
        _ = revision
        let code = pairStore.read() ?? pairStore.loadOrGenerate()
        guard let directory = server.runningDirectory else {
            return (nil, code, "")
        }
        let hostPort = "127.0.0.1:\(directory.port)"
        return (hostPort, code, "\(hostPort):\(code)")
    }

    /// 用户主动行为才复制（安全设计：配对串离开主应用的唯一出口）。
    func copyPairingString() {
        let pairingString = snapshot.pairingString
        guard !pairingString.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pairingString, forType: .string)
    }

    /// 重置=轮换配对码：旧串即刻 401（比对只读当前文件）。
    func resetPairing() {
        _ = pairStore.regenerate()
        revision &+= 1
    }
}
