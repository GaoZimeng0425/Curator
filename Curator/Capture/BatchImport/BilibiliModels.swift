import Foundation

// MARK: - B 站接口形状与错误面（批量收录来源：稍后再看 / 收藏夹）

//
// 字段名以真实返回为准（2026-11-28 用户：「把所有 bili 的接口都对一遍」，参照 BiliSail 的 bili_api 包、
// 本地接口文档克隆 ~/Documents/Learn/bilibili-API-collect，以及不登录就能打的公开接口实测）。
// 教训：此前对照的是 yt-dlp，单测样本又是照着自己写的键名编的——收藏夹内容的列表键写成 medialist
// （真实是 medias），测试全绿、真机必挂。样本一律取自真实返回的形状，取不到的如实注明。
// 登录后的返回形状里只有「需要登录才看得到」的部分（稍后再看列表）没实测过，其余都用公开数据核过。

nonisolated enum BilibiliAPIError: Error, Equatable {
    /// 未登录或登录已过期（code -101）
    case notLoggedIn
    /// 风控拦截（-352 / -412 / -509 / -799）：多半是请求过频或会话被判定异常
    case riskControlled(String)
    case api(code: Int, message: String)
    /// 连不上 bilibili.com / 响应不是 HTTP
    case network(String)
    /// 响应不是预期的 JSON 形状
    case malformed

    /// 按 code 归类：-101 = 未登录；风控类单列（界面要给出「稍后再试」而不是「登录」）。
    static func classify(code: Int, message: String?) -> BilibiliAPIError {
        let text = message ?? ""
        return switch code {
        case -101: .notLoggedIn
        case -352, -412, -509, -799: .riskControlled(text)
        default: .api(code: code, message: text)
        }
    }

    var isNotLoggedIn: Bool {
        self == .notLoggedIn
    }
}

/// B 站接口统一信封：`{ code, message, data }`，code = 0 才有 data。
nonisolated struct BilibiliEnvelope<Value: Decodable>: Decodable {
    let code: Int
    let message: String?
    let data: Value?
}

/// nav 接口的原始数据：未登录时也回 code=0，只是 data.isLogin=false。
nonisolated struct BilibiliNavData: Decodable {
    let isLogin: Bool?
    let mid: Int64?
    let uname: String?
}

/// 登录账号。
nonisolated struct BilibiliAccount: Equatable, Sendable {
    let mid: Int64
    let uname: String
}

extension BilibiliAccount {
    /// isLogin 不为 true 一律不算登录（nil = 接口没给，同样不认）
    init?(navData: BilibiliNavData) {
        guard navData.isLogin == true, let mid = navData.mid else { return nil }
        self.mid = mid
        uname = navData.uname ?? ""
    }
}

/// 一条视频。稍后再看用 owner / desc / pic，收藏夹用 upper / intro / cover——两套键名都认。
nonisolated struct BilibiliVideo: Decodable, Equatable, Sendable {
    let bvid: String
    let title: String
    let cover: String?
    let summary: String?
    /// 秒
    let duration: Int?
    let author: String?

    private enum CodingKeys: String, CodingKey {
        case bvid, title, cover, duration, owner, upper, desc, intro, pic
    }

    private nonisolated struct Author: Decodable {
        let name: String?
    }

    init(bvid: String, title: String, cover: String?, summary: String?, duration: Int?, author: String?) {
        self.bvid = bvid
        self.title = title
        self.cover = cover
        self.summary = summary
        self.duration = duration
        self.author = author
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // 没有 bvid 的条目（音频 / 合集等）不成视频条目，由客户端滤掉——但不能让它拖垮整页解码
        bvid = (try? container.decodeIfPresent(String.self, forKey: .bvid)) ?? ""
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        cover = (try? container.decodeIfPresent(String.self, forKey: .cover))
            .flatMap(Self.https)
            ?? (try? container.decodeIfPresent(String.self, forKey: .pic)).flatMap(Self.https)
            .flatMap(Self.nonEmpty)
        duration = try? container.decodeIfPresent(Int.self, forKey: .duration)
        summary = (try? container.decodeIfPresent(String.self, forKey: .desc))
            ?? (try? container.decodeIfPresent(String.self, forKey: .intro))
        author = (try? container.decodeIfPresent(Author.self, forKey: .owner))?.name
            ?? (try? container.decodeIfPresent(Author.self, forKey: .upper))?.name
    }

    /// 条目链接一律落 canonical 视频页——与单条收录同一把判重 key（BR3.1 同口径）。
    var canonicalURL: String {
        BilibiliVideoLink.canonicalURL(bvid: bvid).absoluteString
    }

    /// 封面升 https（接口常给 //i0.hdslb.com/... 或 http://）。
    private static func https(_ raw: String) -> String? {
        if raw.hasPrefix("//") {
            return "https:" + raw
        }
        if raw.hasPrefix("http://") {
            return "https://" + raw.dropFirst("http://".count)
        }
        return raw.hasPrefix("https://") ? raw : nil
    }

    private static func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// 稍后再看全量：`data: { count, list }`，接口一次给完、不分页；列表为空时 `list` 是 null。
nonisolated struct BilibiliWatchLaterPage: Decodable {
    let count: Int?
    let list: [BilibiliVideo]?
}

nonisolated struct BilibiliFolder: Decodable, Identifiable, Equatable, Sendable {
    let id: Int64
    let title: String
    let mediaCount: Int?

    private enum CodingKeys: String, CodingKey {
        case id, title
        case mediaCount = "media_count"
    }

    /// 默认收藏夹的 title 可能为空——给它一个说得出口的名字，标签才落得下来
    var displayName: String {
        title.isEmpty ? "默认收藏夹" : title
    }
}

/// 收藏夹清单：`data: { count, list }`。
nonisolated struct BilibiliFolderList: Decodable {
    let list: [BilibiliFolder]
}

/// 收藏夹内容的一页：`data: { medias: [...], info: { media_count, … }, has_more }`。
/// 列表字段叫 medias（BiliSail 与接口文档同；2026-11-28 用公开收藏夹核对过真实返回）。
/// 空收藏夹时 medias 是 null。
nonisolated struct BilibiliFolderPage: Decodable {
    /// 夹内条目；空收藏夹 / 没有匹配项时接口给 null
    let medias: [BilibiliVideo]?
    /// 接口给的「还有下一页」；没给就靠总条数判断
    let hasMore: Bool?
    /// 夹内总条数（info.media_count）
    let totalCount: Int?

    private enum CodingKeys: String, CodingKey {
        case medias, info
        case hasMore = "has_more"
    }

    private enum InfoKeys: String, CodingKey {
        case mediaCount = "media_count"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        medias = try? container.decodeIfPresent([BilibiliVideo].self, forKey: .medias)
        hasMore = Self.flag(container)
        let info = try? container.nestedContainer(keyedBy: InfoKeys.self, forKey: .info)
        totalCount = info.flatMap {
            (try? $0.decodeIfPresent(Int.self, forKey: .mediaCount))
                ?? (try? $0.decodeIfPresent(String.self, forKey: .mediaCount)).flatMap(Int.init)
        }
    }

    /// has_more 多半是 true / false；BiliSail 也兼容 1 / 0
    private static func flag(_ container: KeyedDecodingContainer<CodingKeys>) -> Bool? {
        if let bool = try? container.decodeIfPresent(Bool.self, forKey: .hasMore) {
            return bool
        }
        if let number = try? container.decodeIfPresent(Int.self, forKey: .hasMore) {
            return number != 0
        }
        return nil
    }
}
