import CoreGraphics
import Foundation
import Kingfisher

// MARK: - 图片加载状态（纯逻辑：状态怎么变、失败分哪几种、占位多大）

//
// 画面在 Views/Wiki/LoadingImage；正文图在 WebView 里另有一份脚本（MarkdownImageLoading），文字与令牌共用。

/// 读屏与界面共用的几句话
nonisolated enum ImageStatusText {
    static let loading = "图片加载中"
    static let failed = "图没加载出来"
    static let retry = "图没加载出来，点一下重试"
    /// 地方小、放不下整句
    static let retryShort = "重试"
}

/// 一张图加载到哪一步
nonisolated enum ImagePhase: Equatable {
    /// 正在取；还在找图片地址也算
    case loading
    /// aspect = 宽 / 高
    case loaded(aspect: CGFloat)
    /// 没取回来，再取一次可能就好
    case failed
    /// 没有图：没给地址、地址坏了、取回来的不是图。再取也一样
    case unavailable

    var isLoaded: Bool {
        if case .loaded = self {
            return true
        }
        return false
    }

    /// 取回来了
    static func received(_ size: CGSize) -> ImagePhase {
        size.width > 0 && size.height > 0 ? .loaded(aspect: size.width / size.height) : .unavailable
    }

    /// 取的时候出错。已经出图的不受影响；取消（滑出屏幕）不算失败，回来会接着取
    func afterFailure(_ error: any Error) -> ImagePhase {
        guard self == .loading else { return self }
        return switch ImageFailure(error) {
        case .cancelled: .loading
        case .temporary: .failed
        case .permanent: .unavailable
        }
    }

    /// 点了重试，或重新出现在屏幕上：只有失败的重新取
    var afterRetry: ImagePhase {
        self == .failed ? .loading : self
    }
}

/// 失败分三种：点重试有没有用，看它
nonisolated enum ImageFailure: Equatable {
    case cancelled
    /// 断网、超时、服务器一时出错
    case temporary
    /// 地址坏了（404 等）、取回来的不是图
    case permanent

    init(_ error: any Error) {
        switch error {
        case let error as URLError: self.init(error)
        case let error as KingfisherError: self.init(error)
        default: self = .temporary
        }
    }

    private init(_ error: URLError) {
        switch error.code {
        case .cancelled:
            self = .cancelled
        case .badURL, .unsupportedURL, .fileDoesNotExist, .fileIsDirectory, .noPermissionsToReadFile,
             .appTransportSecurityRequiresSecureConnection, .httpTooManyRedirects, .redirectToNonExistentLocation,
             .userAuthenticationRequired, .cannotDecodeRawData, .cannotDecodeContentData, .dataLengthExceedsMaximum:
            self = .permanent
        default:
            self = .temporary
        }
    }

    private init(_ error: KingfisherError) {
        switch error {
        case let .requestError(reason):
            switch reason {
            case .emptyRequest, .invalidURL: self = .permanent
            default: self = .cancelled
            }
        case let .responseError(reason):
            self.init(reason)
        case .cacheError:
            self = .temporary
        case .imageSettingError(.notCurrentSourceTask):
            self = .cancelled
        case .processorError, .imageSettingError:
            self = .permanent
        }
    }

    private init(_ reason: KingfisherError.ResponseErrorReason) {
        switch reason {
        case let .invalidHTTPStatusCode(response): self.init(status: response.statusCode)
        case let .URLSessionError(underlying): self.init(underlying)
        case .cancelledByDelegate: self = .permanent
        default: self = .temporary
        }
    }

    /// 服务器忙、限流、超时的再试可能好；其余错误码是这个地址本身不行
    private init(status: Int) {
        self = [408, 425, 429].contains(status) || (500 ..< 600).contains(status) ? .temporary : .permanent
    }
}

/// 封面占多大：高度封顶，宽度随比例
nonisolated enum CoverPlacement {
    /// 出图后按真实比例；没出图时按上次看到的比例，没看过就用默认比例
    static func aspect(phase: ImagePhase, remembered: CGFloat?) -> CGFloat {
        if case let .loaded(aspect) = phase {
            return aspect
        }
        return remembered ?? Design.Metrics.gridImageAspect
    }

    /// 宽度上限 = 封顶高度 × 宽高比，于是高度自然不超过封顶高度，也不会撑满整行
    static func maxWidth(aspect: CGFloat) -> CGFloat {
        Design.Metrics.detailCoverMaxHeight * aspect
    }
}

/// 看过的封面记住宽高比：再打开时占位直接就是真实比例，出图不跳。只记在内存里，退出应用就忘
@MainActor
final class CoverAspectMemo {
    static let shared = CoverAspectMemo()
    private var aspects: [PreviewSource: CGFloat] = [:]

    func aspect(of source: PreviewSource) -> CGFloat? {
        aspects[source]
    }

    func remember(_ phase: ImagePhase, of source: PreviewSource) {
        if case let .loaded(aspect) = phase {
            aspects[source] = aspect
        }
    }
}
