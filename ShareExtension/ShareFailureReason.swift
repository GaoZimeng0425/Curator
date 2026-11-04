import Foundation

// MARK: - 分享失败原因（entities.md / Q1=A）

/// 失败原因枚举：即时失败提示的唯一数据源——扩展 UI 不自判状态，
/// 只消费这里的四态（BR3.8）。
enum ShareFailureReason: Equatable {
    /// 目录缺失或连接拒绝（含上次运行残留的 stale 目录）
    case appNotRunning
    /// 已连接但响应超 5s（客户端断开按失败呈现）
    case channelUnreachable
    /// 401 鉴权失败 / 400 载荷不合法 / 413 图片超限 / 500 服务端处理失败
    case serverRejected(status: Int)
    /// 分享项类型不受支持或不可读——直接失败提示，不静默丢
    case invalidItem
}

// MARK: - 失败态呈现映射（T7⑥ / NFR6.2 纯函数）

/// 静态文案 + 系统控件的语义面：messageKey 是稳定锚（测试与未来本地化挂它），
/// message 中文直写；showsOpenCurator 承载「打开 Curator」动作存在性。
struct ShareFailurePresentation {
    let messageKey: String
    let message: String
    let showsOpenCurator: Bool
}

/// 纯函数映射：任何调用方（含测试）零 IO 零状态——NFR6.2 的语义面单测就锚在这里。
enum ShareFailureMapping {
    static func presentation(for reason: ShareFailureReason) -> ShareFailurePresentation {
        // 四态全部给「打开 Curator」出口：W5.6 任一失败态的既定语义——
        // 拉起主应用后由用户手动重发，扩展绝不自动重发（BR3.8）
        switch reason {
        case .appNotRunning:
            ShareFailurePresentation(
                messageKey: "share.failure.appNotRunning",
                message: "Curator 未在运行，本次分享未收录",
                showsOpenCurator: true
            )
        case .channelUnreachable:
            ShareFailurePresentation(
                messageKey: "share.failure.channelUnreachable",
                message: "连接 Curator 超时，本次分享未收录",
                showsOpenCurator: true
            )
        case let .serverRejected(status):
            ShareFailurePresentation(
                messageKey: "share.failure.serverRejected",
                message: "Curator 拒绝了本次提交（HTTP \(status)）",
                showsOpenCurator: true
            )
        case .invalidItem:
            ShareFailurePresentation(
                messageKey: "share.failure.invalidItem",
                message: "不支持的分享内容类型",
                showsOpenCurator: true
            )
        }
    }
}
