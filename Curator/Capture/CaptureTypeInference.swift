import Foundation

// MARK: - 类型识别纯函数（BR2.1 / W3）

/// 收录类型启发式：enum 命名空间 + static，零 IO 零状态——
/// 识别跑在面板每次输入路径上，任何等待都会顶掉 NFR2 的交互预算。
enum CaptureTypeInference {
    /// 视频域名清单是设计决策而非穷举：主站 + 短链域各一条；
    /// 清单外站点宁可保守归 article 也不猜视频（用户可改，AC1.1.2）。
    nonisolated static let videoLinkHosts: Set<String> = [
        "youtube.com",
        "youtu.be",
        "bilibili.com",
        "b23.tv",
        "vimeo.com",
    ]

    /// 为什么 nonisolated：纯字符串/URL 判定不碰任何 actor 状态，
    /// 与 URLNormalizer 同理——供任意隔离域同步调用（沿 U1 纯函数约定）。
    nonisolated static func infer(_ payload: CapturePayload) -> ItemType {
        // 调用方已知类型直传（扩展识别结果），启发式不做二次猜测
        if let suggestedType = payload.suggestedType {
            return suggestedType
        }
        switch payload.source {
        case .url:
            return matchesVideoHost(payload.value) ? .videoLink : .article
        case .imageData:
            return .designImage
        case .name:
            return .techStack
        }
    }

    /// 域名命中判「本域或任意子域」：www. 前缀与移动端子域（m.youtube.com）
    /// 都是同一站点，逐字符相等会把最常见的粘贴形态漏判成 article。
    private nonisolated static func matchesVideoHost(_ raw: String) -> Bool {
        guard let host = URL(string: raw)?.host?.lowercased() else { return false }
        return videoLinkHosts.contains { domain in
            host == domain || host.hasSuffix(".\(domain)")
        }
    }
}
