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

    enum Route: Equatable, Sendable {
        case tree
        case items(dir: String?, page: Int, pageSize: Int)
        case item(id: String)
        case search(query: String, page: Int, pageSize: Int)
        case image(id: String, kind: ImageKind)
    }

    // MARK: 解析

    /// method 为 GET 且路径在 /api/v1/ 命名空间内才成路；其余（含 POST/未知路径）
    /// 一律 nil——由引擎回同构 404，不区分「路径存在但方法错」与「路径不存在」（NFR1 防探测）。
    static func route(method: String, rawTarget: String) -> Route? {
        guard method.uppercased() == "GET" else { return nil }
        // 伪 origin 拼 URLComponents：借系统的 percent-decoding 处理中文目录/搜索词
        guard let components = URLComponents(string: "http://curator.local\(rawTarget)") else {
            return nil
        }
        let path = components.path
        let query = [String: String](
            uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") }
        )

        guard path.hasPrefix(apiPrefix) else { return nil }
        let segments = path.dropFirst(apiPrefix.count)
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)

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
                pageSize: clampPageSize(query["pageSize"])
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
        default:
            return nil
        }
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
