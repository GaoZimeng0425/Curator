import Foundation
import Pulse

// MARK: - 记录器协议

/// 数据层错误留痕协议：日志永远是旁路——不吞错、不改变调用方的 throws 语义，
/// 只保证「出问题时应用内可翻查」。测试注入探针实现，生产用 Pulse 落库实现。
/// （应用内日志查看器 UI 已随裸骨架决议随调试菜单一并退役;留痕通道保留。）
protocol ItemStoreLogging {
    func recordFailure(_ operation: String, error: any Error)
}

// MARK: - Pulse 落库实现

/// nfr-design Q2 决策：数据层错误统一留痕到 Pulse 本地日志库。
/// 只记错误等级、只写本地——不启用 Pulse 的任何网络留痕能力（NFR7.1 零网络）。
struct PulseItemLog: ItemStoreLogging {
    func recordFailure(_ operation: String, error: any Error) {
        // 为什么直写 storeMessage：Pulse 1.x 的 `Pulse` product 不带语法糖 Logger，
        // storeMessage 是稳定的底层入口，参数自带 #file/#line 上下文。
        LoggerStore.default.storeMessage(
            label: "Curator.ItemStore",
            level: .error,
            message: "\(operation) 失败: \(String(describing: error))",
            metadata: nil
        )
    }
}
