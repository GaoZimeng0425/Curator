import Foundation

// MARK: - 只读面路由纯函数（FR1.2/FR1.3/NFR1）

/// 请求行 → 路由值的唯一解析口：路径分派、查询参数解码与钳制、目录参数安全化
/// 全在这层钉死——引擎只消费 Route，业务层拿到的输入已是可信形状（边界校验铁律）。
nonisolated enum RemoteReadRouter {
    static let apiPrefix = "/api/v1/"
    /// FR1.3 移动端分页口径：默认 50、上限 200（不受 MCP 200/100 截断约束）
    static let defaultPageSize = 50
    static let maxPageSize = 200

    enum ImageKind: String, Equatable, Sendable {
        case cover
        case preview
    }

    /// items 过滤参数（FR4.1 · 261122-android-share-capture 增补批）：tag/starred/status
    /// 三键与分页正交、可叠乘（AND）；非法值忽略该键不整条拒（宽松读面语义），
    /// 全空 = 无过滤（与既有查询形状零差异）。
    struct ItemFilter: Equatable, Sendable {
        var tag: String?
        var starred: Bool?
        var status: ItemStatus?

        var isEmpty: Bool {
            tag == nil && starred == nil && status == nil
        }

        /// 内存投影过滤（纯函数，FR4.1）：tag 精确匹配 / starred 布尔 / status 枚举——AND 叠乘。
        func matches(_ item: WikiItem) -> Bool {
            if let tag, !item.tags.contains(tag) {
                return false
            }
            if let starred, item.starred != starred {
                return false
            }
            if let status, item.status != status {
                return false
            }
            return true
        }
    }

    enum Route: Equatable, Sendable {
        case tree
        case items(dir: String?, page: Int, pageSize: Int, filter: ItemFilter?)
        case item(id: String)
        case search(query: String, page: Int, pageSize: Int)
        case image(id: String, kind: ImageKind)
        case tags
        /// 侧栏结构（2026-11-29，手机抽屉与 Mac 侧栏同构）：scopes + 目录组 + 标签组一次给齐，
        /// 与其它读端点一样只读内存投影
        case sidebar
        /// 来源列表（2026-11-29）：Mac 上「同步」保存下来的 B 站 / Dia 列表——各有哪些清单、某一页清单里有哪些条目。
        /// 只读这份保存的列表，不是库条目
        case sources
        case sourceItems(source: SourceSection, shelf: String, page: Int, pageSize: Int)
        /// Wiki 页（2026-12-01：Mac 能看的手机也要能看）：页列表 / 一页的内容
        case wikiPages
        case wikiPage(slug: String)
        // 手机写面（FR2.2 · 261122-android-share-capture）：POST 仅限两写路由——
        // 命中后由引擎收体接管（Content-Length 读体），不进 GET 处理链
        case capture
        case move
    }

    /// 请求格式不合法：回 400 并带原因。
    /// 与「不成路」分开——路径或方法不存在、参数取值非法一律回同构的 404（NFR1 防探测）；
    /// 重复参数是请求本身写错了（几乎总是客户端的 bug），说清是哪个参数便于排查，也不暴露路径是否存在
    enum RequestFormatError: Error, Equatable, Sendable {
        /// 同一个参数出现了多次，如 `?tag=a&tag=b`
        case duplicateParameter(String)

        /// 回给客户端的一句原因
        var detail: String {
            switch self {
            case let .duplicateParameter(name):
                "duplicate parameter: \(name)"
            }
        }
    }

    // MARK: 解析

    /// GET 九端点（五端点 + tags，FR4.1；sidebar / sources / source-items，2026-11-29）+ POST 两写路由（仅 `/api/v1/capture` 与
    /// `/api/v1/move`）才成路；其余方法/路径一律 nil——由引擎回同构 404，不区分
    /// 「路径存在但方法错」与「路径不存在」（NFR1 防探测；FR2.2 把 GET-only 姿态
    /// 收敛为「POST 仅限两写路由」；过滤是纯新增查询参数，GET 既有形状不变）。
    /// 请求格式不合法（同一个参数出现多次）时抛 `RequestFormatError`，由引擎回 400；其余不合法一律 nil。
    static func route(method: String, rawTarget: String) throws -> Route? {
        // 伪 origin 拼 URLComponents：借系统的 percent-decoding 处理中文目录/搜索词
        guard let components = URLComponents(string: "http://curator.local\(rawTarget)") else {
            return nil
        }
        let path = components.path

        guard path.hasPrefix(apiPrefix) else { return nil }
        let segments = path.dropFirst(apiPrefix.count)
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)

        // 写路由分派（FR2.2）：POST 只认两个写端点，其余 POST 一律 nil → 404
        if method.uppercased() == "POST" {
            switch segments.first {
            case "capture" where segments.count == 1:
                return .capture
            case "move" where segments.count == 1:
                return .move
            default:
                return nil
            }
        }

        guard method.uppercased() == "GET" else { return nil }
        let query = try queryParameters(components)

        switch segments.first {
        case "tree" where segments.count == 1:
            return .tree
        case "items" where segments.count == 1:
            // 未带 dir = 根目录（合法）；带了则安全化，含 `..`/`.` 段 → 整条拒绝（NFR1）
            var dir: String?
            if let raw = query["dir"] {
                guard let safe = WikiSlug.sanitizedDirectory(raw) else { return nil }
                dir = safe.isEmpty ? nil : safe
            }
            return .items(
                dir: dir,
                page: clampPage(query["page"]),
                pageSize: clampPageSize(query["pageSize"]),
                filter: parseFilter(query)
            )
        case "items" where segments.count == 2:
            let id = segments[1]
            guard isItemID(id) else { return nil }
            return .item(id: id)
        case "search" where segments.count == 1:
            return .search(
                query: query["q"] ?? "",
                page: clampPage(query["page"]),
                pageSize: clampPageSize(query["pageSize"])
            )
        case "images" where segments.count == 2:
            let id = segments[1]
            guard isItemID(id), let kindRaw = query["kind"],
                  let kind = ImageKind(rawValue: kindRaw)
            else { return nil }
            return .image(id: id, kind: kind)
        case "tags" where segments.count == 1:
            // 标签全集+计数（FR4.1）：GET 第六端点，与 items 同级只读资源
            return .tags
        default:
            // 2026-11-29 新增的三个只读端点单独放一个函数：免得这里的分支复杂度过 lint 红线
            return sidebarAndSourcesRoute(
                segments.first,
                segmentCount: segments.count,
                query: query,
                wikiSlug: segments.count == 2 ? segments[1] : nil
            )
        }
    }

    /// 2026-11-29 新增的三个只读端点：sidebar / sources / source-items
    private static func sidebarAndSourcesRoute(
        _ first: String?,
        segmentCount: Int,
        query: [String: String],
        wikiSlug: String? = nil
    ) -> Route? {
        switch first {
        case "sidebar" where segmentCount == 1:
            // 侧栏结构：与 Mac 侧栏同一投影——scopes / 目录组 / 标签组
            return .sidebar
        case "sources" where segmentCount == 1:
            // 来源列表：B 站 / Dia 各有哪些清单
            return .sources
        case "wiki" where segmentCount == 1:
            return .wikiPages
        case "wiki" where segmentCount == 2:
            // 页名经路径段传（URLComponents 已解码中文）；不合法 → 不成路（同构 404）
            guard let slug = wikiSlug, WikiPageCodec.isValidSlug(slug) else { return nil }
            return .wikiPage(slug: slug)
        case "source-items" where segmentCount == 1:
            // 某一页清单的条目。source 只认两个来源、shelf 是清单 id（经 query 传：id 里有冒号、#、/ 等，
            // 不能放进路径段）；缺了或非法 → 整条不成路。没同步过 / 清单不存在由业务层回 404
            guard let sourceRaw = query["source"],
                  let source = SourceSection(rawValue: sourceRaw),
                  let shelf = query["shelf"], !shelf.isEmpty
            else { return nil }
            return .sourceItems(
                source: source,
                shelf: shelf,
                page: clampPage(query["page"]),
                pageSize: clampPageSize(query["pageSize"])
            )
        default:
            return nil
        }
    }

    // MARK: 查询参数

    /// 查询参数 → 字典。同一个参数出现多次是请求写错了：抛错。
    /// 此前用 Dictionary(uniqueKeysWithValues:)，它遇到重复键不是报错，而是让整个进程崩溃
    static func queryParameters(_ components: URLComponents) throws -> [String: String] {
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            guard query.updateValue(item.value ?? "", forKey: item.name) == nil else {
                throw RequestFormatError.duplicateParameter(item.name)
            }
        }
        return query
    }

    // MARK: 过滤参数解析（FR4.1：非法值忽略该键——宽松读面，不整条拒）

    /// tag 非空（trim 后）才有效；starred 只认 true/false；status 只认四值枚举。
    /// 全部键空/非法 → nil（等价无过滤，既有响应形状不变）。
    static func parseFilter(_ query: [String: String]) -> ItemFilter? {
        let rawTag = query["tag"]?.trimmingCharacters(in: .whitespaces)
        let tag = rawTag?.isEmpty == true ? nil : rawTag
        let starred: Bool? = switch query["starred"] {
        case "true": true
        case "false": false
        default: nil
        }
        let status = query["status"].flatMap(ItemStatus.init(rawValue:))
        let filter = ItemFilter(tag: tag, starred: starred, status: status)
        return filter.isEmpty ? nil : filter
    }

    // MARK: 参数钳制（分页边界唯一口径）

    /// page 缺省/非数/小于 1 → 1；超大值放行（越界页由 paginate 收敛为空页）。
    static func clampPage(_ raw: String?) -> Int {
        guard let raw, let value = Int(raw) else { return 1 }
        return max(1, value)
    }

    /// pageSize 缺省/非数/小于 1 → 默认 50；超过上限钳到 200（FR1.3）。
    static func clampPageSize(_ raw: String?) -> Int {
        guard let raw, let value = Int(raw) else { return defaultPageSize }
        return min(max(1, value), maxPageSize)
    }

    // MARK: 目录参数安全化（拒绝 `..`，NFR1）

    /// 目录参数安全化：拒绝绝对路径与 `..`/`.` 段（WikiSlug.sanitizedDirectory 同语义）。
    /// 返回 nil = 非法输入 → 整条路由拒绝；空串 = 根目录。
    static func sanitizedDir(_ raw: String) -> String? {
        WikiSlug.sanitizedDirectory(raw)
    }

    /// 条目 id 形状：8 位小写 hex（WikiID.derive 产物）——先挡形状再进业务层。
    static func isItemID(_ raw: String) -> Bool {
        raw.count == 8 && raw.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }
}
