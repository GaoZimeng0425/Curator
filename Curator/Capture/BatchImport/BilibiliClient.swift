import Foundation
import os

// MARK: - B 站接口客户端（稍后再看 / 收藏夹清单与内容；传输层注入）

//
// 接口与 BiliSail（packages/bili_api）一致，2026-11-28 逐个对过：
// - nav 查登录态；
// - /x/v2/history/toview 取稍后再看：一次给完、不分页（此前用 yt-dlp 的 /toview/web 分页取法，已改）；
// - fav/folder/created/list-all 列收藏夹；fav/resource/list 取夹内视频（列表键是 medias）。
// 都不需要额外签名，只认登录 cookie。
// 收藏夹分页不能全信：每页都按 bvid 去重，「本页为空 / has_more 为假 / 够数」即停。

/// 传输端口：给路径和查询参数，回原始响应体。生产实现 = 带 Cookie 头的 URLSession 请求
/// （BilibiliSession）；单测注入回放桩——登录后的真实返回本机测不了，
/// 分页与解码逻辑必须能脱离网络验证。
protocol BilibiliTransport {
    func get(_ path: String, query: [String: String]) async throws -> Data
}

@MainActor
final class BilibiliClient {
    static let navPath = "/x/web-interface/nav"
    static let watchLaterPath = "/x/v2/history/toview"
    static let folderListPath = "/x/v3/fav/folder/created/list-all"
    static let folderVideosPath = "/x/v3/fav/resource/list"
    static let pageSize = 20
    /// 分页硬顶：正常清单远到不了，只防接口翻页参数失效时停不下来
    static let maxPages = 500

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Curator", category: "bilibili")

    private let transport: any BilibiliTransport
    /// 上次查到的账号（收藏夹清单要用自己的 mid）
    private(set) var account: BilibiliAccount?

    init(transport: any BilibiliTransport) {
        self.transport = transport
    }

    /// 查登录态：未登录 / 已过期抛 notLoggedIn。
    func refreshAccount() async throws -> BilibiliAccount {
        let data = try await decoded(BilibiliNavData.self, path: Self.navPath, query: [:])
        guard let account = BilibiliAccount(navData: data) else {
            throw BilibiliAPIError.notLoggedIn
        }
        self.account = account
        return account
    }

    /// 稍后再看全量：接口一次给完，不分页；列表为空时 list 是 null。同一个视频只留一条。
    func watchLater() async throws -> [BilibiliVideo] {
        let data = try await decoded(BilibiliWatchLaterPage.self, path: Self.watchLaterPath, query: [:])
        var seen = Set<String>()
        return (data.list ?? []).filter(Self.isVideo).filter { seen.insert($0.bvid).inserted }
    }

    func favoriteFolders() async throws -> [BilibiliFolder] {
        let mid = try await refreshAccount().mid
        let data = try await decoded(BilibiliFolderList.self, path: Self.folderListPath, query: ["up_mid": String(mid)])
        return data.list
    }

    func favoriteVideos(folderID: Int64) async throws -> [BilibiliVideo] {
        var seen = Set<String>()
        var videos: [BilibiliVideo] = []
        // 看过的条目数（含非视频）：与 info.media_count 比较，判断是否取完
        var examined = 0
        for page in 1 ... Self.maxPages {
            let data = try await decoded(
                BilibiliFolderPage.self,
                path: Self.folderVideosPath,
                query: [
                    "media_id": String(folderID),
                    "pn": "\(page)",
                    "ps": "\(Self.pageSize)",
                    "keyword": "",
                    "order": "mtime",
                    "type": "0",
                    "tid": "0",
                    "platform": "web",
                ]
            )
            let items = data.medias ?? []
            examined += items.count
            videos += items.filter(Self.isVideo).filter { seen.insert($0.bvid).inserted }
            if items.isEmpty || data.hasMore == false {
                break
            }
            if let total = data.totalCount, examined >= total {
                break
            }
        }
        return videos
    }

    // MARK: 内部

    /// 夹内可能混着音频 / 合集等非视频条目（没有 bvid）：成不了视频条目，先滤掉。
    private nonisolated static func isVideo(_ video: BilibiliVideo) -> Bool {
        video.bvid.hasPrefix("BV")
    }

    /// 出网 + 拆信封：code ≠ 0 按码归类上抛，data 缺席算形状不对。
    private func decoded<Value: Decodable>(_ type: Value.Type, path: String, query: [String: String]) async throws -> Value {
        let data = try await transport.get(path, query: query)
        let envelope: BilibiliEnvelope<Value>
        do {
            envelope = try JSONDecoder().decode(BilibiliEnvelope<Value>.self, from: data)
        } catch {
            // 形状不对时把是哪个接口、回了什么记进系统日志（只记开头一小段）：
            // 「返回内容看不懂」单凭这句话没法查——2026-11-28 收藏夹列表键写错就是这么漏过去的
            let prefix = String(decoding: data.prefix(300), as: UTF8.self).replacingOccurrences(of: "\n", with: " ")
            Self.log.error("B 站接口 \(path, privacy: .public) 的返回不是预期形状（\(data.count) 字节）：\(prefix, privacy: .public)")
            throw BilibiliAPIError.malformed
        }
        if envelope.code != 0 {
            throw BilibiliAPIError.classify(code: envelope.code, message: envelope.message)
        }
        guard let value = envelope.data else { throw BilibiliAPIError.malformed }
        return value
    }
}
