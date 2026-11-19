import Foundation

// MARK: - B 站链接解析纯函数（契约 C2；BR1.1-BR1.3）

/// u1 拥有、u3 消费的完整表面（契约 C2 签名钉死）：四个静态函数、零网络零状态——
/// 播放器由存量 item.url 现场解析，不落盘改写（ADR-003 边界）。
/// u3 三态判定（契约 C2 回签版，2026-11-19）：bvid(fromDirect:) 返回 BV 形态
/// （hasPrefix "BV"）→ 可播（构造 playerURL）；返回 av 形态或 isShortLink →
/// 退化「在 B 站打开」（av 无编排期换 bvid，站内播放必坏参数）；其它 → 不呈现播放区。
/// 旧口径「bvid(fromDirect:) != nil → 可播」已被 av 形态非 nil 的事实推翻，作废。
nonisolated enum BilibiliVideoLink {
    /// 直链形态承认的 host（BR1.1）：主站三形态；live.bilibili.com / b23.tv 不在此列。
    private static let directHosts: Set<String> = [
        "bilibili.com", "www.bilibili.com", "m.bilibili.com",
    ]
    /// bvid 定长号：「BV」前缀 + 10 位 [0-9A-Za-z]（entities 校验口径）。
    private static let bvidBodyLength = 10

    /// 仅静态解析直链（BR1.1）：
    /// - bilibili.com/www/m 的 `/video/BV…` → bvid 原样大小写返回（bvid 区分大小写，BR1.3）；
    /// - `/video/av…` → 「av<数字>」形态返回，待编排期经 C3 换 bvid（BR2.1/AC1.1.4）；
    /// - b23.tv 短链 / 番剧 ss/ep / live / 非 B 站 → nil（识别类 first-match，FR1.4）。
    static func bvid(fromDirect url: URL) -> String? {
        guard
            let host = url.host?.lowercased(),
            directHosts.contains(host)
        else { return nil }
        let segments = url.path.split(separator: "/").map(String.init)
        guard segments.count >= 2, segments[0].lowercased() == "video" else { return nil }
        return token(fromVideoSegment: segments[1])
    }

    /// 短链判定（BR1.2 触发条件）：仅 b23.tv（任意路径）。
    static func isShortLink(_ url: URL) -> Bool {
        url.host?.lowercased() == "b23.tv"
    }

    /// canonical 视频页（BR1.3）：`https://www.bilibili.com/video/<bvid>`——
    /// 落盘 id/url 的派生基准（AC1.1.1）。bvid 区分大小写，原样拼接不归一。
    static func canonicalURL(bvid: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.bilibili.com"
        components.path = "/video/\(bvid)"
        // 强解包的正当性：scheme/host 是常量、path 由 [0-9A-Za-z] token 拼成，
        // URLComponents 无失败路径；契约 C2 钉死返回非 Optional。
        return components.url!
    }

    /// 嵌入播放器地址（契约 C2 钉死参数集与顺序）：u3 点击播放时现场构造，本单元不消费。
    static func playerURL(bvid: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "player.bilibili.com"
        components.path = "/player.html"
        components.queryItems = [
            URLQueryItem(name: "bvid", value: bvid),
            URLQueryItem(name: "autoplay", value: "1"),
            URLQueryItem(name: "danmaku", value: "0"),
            URLQueryItem(name: "high_quality", value: "1"),
        ]
        return components.url!
    }

    // MARK: 私有

    /// `/video/` 后第一段 → BV / av 形态 token；其余（番剧 ss/ep、专栏、乱路径）→ nil。
    private static func token(fromVideoSegment segment: String) -> String? {
        // BV 形态：定长 12 位、前缀严格大写「BV」——返回原串保留大小写（BR1.3）
        if segment.hasPrefix("BV") {
            let body = segment.dropFirst(2)
            if body.count == bvidBodyLength, body.allSatisfy(isBvidCharacter) {
                return segment
            }
        }
        // av 形态：前缀不区分大小写、后缀纯数字；统一折叠为「av<数字>」（BR2.1 换 aid 用）
        guard
            segment.count > 2,
            segment.prefix(2).lowercased() == "av",
            segment.dropFirst(2).allSatisfy(\.isNumber)
        else { return nil }
        return "av" + segment.dropFirst(2)
    }

    private static func isBvidCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber)
    }
}
