import Foundation

// MARK: - 来源读取的错误转成给人看的一句话

//
// 授权被拒 / Dia 没开 / B 站没登录 / 风控 / 本机没有可用的 GitHub 登录……各有各的处理方式，界面上要说明白下一步做什么。
// 单独成一个小类型：来源浏览器本身只留状态与动作。

enum SourceMessage {
    static func describe(_ error: any Error) -> String {
        if let error = error as? DiaTabReaderError {
            return describeDia(error)
        }
        if let error = error as? BilibiliAPIError {
            return describeBilibili(error)
        }
        if let error = error as? GitHubStarsError {
            return describeGitHub(error)
        }
        return error.localizedDescription
    }

    /// GitHub 的「没有登录」已经带着该怎么办的那句话（没装 gh / 没登录 / 过期各说各的），原样给
    static func describeGitHub(_ error: GitHubStarsError) -> String {
        switch error {
        case let .notLoggedIn(hint): hint
        case let .rateLimited(message): "GitHub 限流了（\(message)）——过一会儿再同步"
        case let .api(message): "GitHub 接口返回错误：\(message)"
        case let .network(message): "连不上 GitHub：\(message)"
        case .malformed: "GitHub 返回的内容看不懂（接口可能变了）"
        }
    }

    static func describeDia(_ error: DiaTabReaderError) -> String {
        switch error {
        case .notRunning: "Dia 没在运行——打开 Dia 后再同步"
        case .denied: "系统没有允许 Curator 控制 Dia：到「系统设置 › 隐私与安全性 › 自动化」里打开"
        case let .failed(message): "读取 Dia 失败：\(message)"
        }
    }

    /// 未登录单列（界面出登录入口），其余带原因记成 failed
    static func bilibiliState(after error: any Error) -> SourceBrowser.BilibiliState {
        if let error = error as? BilibiliAPIError {
            return error.isNotLoggedIn ? .loggedOut : .failed(describeBilibili(error))
        }
        return .failed(error.localizedDescription)
    }

    static func describeBilibili(_ error: BilibiliAPIError) -> String {
        switch error {
        case .notLoggedIn: "B 站未登录或登录已过期"
        case let .riskControlled(message): "B 站风控拦截（\(message)）——稍等几分钟再试"
        case let .api(code, message): "B 站接口返回错误 \(code)：\(message)"
        case let .network(message): "连不上 B 站：\(message)"
        case .malformed: "B 站返回的内容看不懂（接口可能变了）"
        }
    }
}
