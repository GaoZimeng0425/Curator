import Foundation

// MARK: - 抓正文的状态与结果（「重新收集」与收录后的后台抓取写同一份）

//
// 2026-12-26 用户：「现在没有loading 状态, 我都不知道是没生效还是失败了还是慢」。
// 此前状态只活在详情页那块空态自己手里：菜单里点的没有任何反应，切走再回来也看不到结果。
// 现在按条目记在 WikiCaptureService.bodyFetches，详情页、列表行、网格卡片、菜单读的是同一份。

/// 重新收集的结果（WikiCaptureService.recollect）。
nonisolated enum RecollectOutcome: Equatable, Sendable {
    /// 正文已补上
    case bodyFilled
    /// 等的时候正文已经被别处写上了：不动它，本次只补了缺的元数据
    case keptBody
    /// 已有正文，抓到了新的：记在 pendingReplacements 里，等用户点头才换
    case awaitingConfirmation
    /// 已有正文，新抓到的和原来一样
    case unchanged
    /// 试过了但没拿到正文；原因记在 bodyFetches 里
    case bodyUnavailable
    /// 这条本来就不抓正文（B 站视频页走内嵌播放器等）
    case notExtractable
    /// 这条正在抓，这一次没有另起
    case alreadyRunning
}

/// 一条条目抓正文走到哪了。没有记录 = 没在抓，也没有失败过（或已经抓到）。
nonisolated enum BodyFetchStatus: Equatable, Sendable {
    case fetching(since: Date)
    case failed(BodyFetchFailure)

    /// 抓了这么多秒还没好，界面改口说网站慢
    static let slowAfterSeconds: TimeInterval = 10
}

/// 没抓到正文的原因：能分清的都分清，分不清的不猜成某一种。
nonisolated enum BodyFetchFailure: Equatable, Sendable {
    /// 设置里关了正文提取
    case extractionDisabled
    case httpStatus(Int)
    case offline
    case timedOut
    case unreachable
    /// 网站没报错，但没拿到正文（要登录 / 内容太少 / 离屏页面没在时限内打开，三者从结果上分不开）
    case noArticle
    /// 网站没报错，但没拿到该有的那个区块（README / Product Hunt 介绍）
    case blockMissing(String)
    case saveFailed(String)

    /// 正文没拿到时归因：提取关着就是没去抓；否则看抓网页那一步报了什么错。
    init(fetchError: (any Error)?, extractionEnabled: Bool) {
        guard extractionEnabled else {
            self = .extractionDisabled
            return
        }
        switch fetchError {
        case let MetadataFetchError.httpStatus(code)?:
            self = .httpStatus(code)
        case let error as URLError:
            self = Self.network(error.code)
        default:
            self = .noArticle
        }
    }

    private static func network(_ code: URLError.Code) -> BodyFetchFailure {
        switch code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: .offline
        case .timedOut: .timedOut
        default: .unreachable
        }
    }

    var explanation: String {
        switch self {
        case .extractionDisabled: "设置里的「收录链接时提取正文」关着，打开后再试。"
        case let .httpStatus(code): Self.explanation(httpStatus: code)
        case .offline: "没有网络，连上后再试。"
        case .timedOut: "网站太久没有响应，可以稍后再试。"
        case .unreachable: "连不上这个网站，可以稍后再试。"
        case .noArticle: "没从页面里认出正文：可能要登录才能看、内容太少，或者页面打开得太慢。"
        case let .blockMissing(name): "这次没拿到 \(name)，可能是访问太频繁，过一会儿再试。"
        case let .saveFailed(reason): "正文没能存下来：\(reason)"
        }
    }

    private static func explanation(httpStatus code: Int) -> String {
        switch code {
        case 404, 410: "网站说这个页面已经不在了（\(code)）。"
        case 401, 403: "网站拒绝了访问（\(code)），可能要登录才能看。"
        case 429: "网站嫌访问太频繁（\(code)），过一会儿再试。"
        case 500...: "网站出错了（\(code)），过一会儿再试。"
        default: "网站返回了错误（\(code)）。"
        }
    }
}
