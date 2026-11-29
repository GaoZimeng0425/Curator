import CryptoKit
import Foundation

// MARK: - 状态四段（详情可选分段，R2 裁决；存量 frontmatter 无此键 = 未设置）

nonisolated enum ItemStatus: String, CaseIterable, Codable, Sendable {
    case wants
    case tried
    case using
    case abandoned

    var title: String {
        switch self {
        case .wants: "想试"
        case .tried: "已装"
        case .using: "在用"
        case .abandoned: "放弃"
        }
    }
}

// MARK: - 条目来源（存量归一：report → migration）

nonisolated enum WikiSource: String, Codable, CaseIterable {
    case manual
    case `extension`
    case share
    case migration
    /// 同步（2026-11-27）：从 Dia / B 站成批收进「待整理」
    case sync

    var title: String {
        switch self {
        case .manual: "手动"
        case .extension: "浏览器扩展"
        case .share: "分享菜单"
        case .migration: "迁移"
        case .sync: "同步"
        }
    }
}

// MARK: - 资料库条目（文件树事实来源的内存投影）

/// 纯值类型——文件是事实来源，本类型只是解析结果/写入输入。
/// `path` 为相对资料库根的路径（如 `_inbox/ghostty-a1b2c3d4.md`）；
/// 仅 `Image` 相对根解析（`images/<id>.<ext>`），移动 md 不影响图片定位。
nonisolated struct WikiItem: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var url: String?
    var site: String?
    /// 存量五类闭集；砍掉的只是 UI 分区，类型本身保留用于图标/导出版式。
    var type: ItemType
    var tags: [String]
    var starred: Bool
    var created: Date
    var source: WikiSource
    /// 一句话描述（og:description 预填），空 = 未抓取到。
    var description: String?
    /// 相对根的图片路径（images/<id>.<ext>）；无图 = nil。
    var image: String?
    /// 封面：远程图片地址（http(s)，MCP / agent 写入）；网格卡片优先用它，缺省才去抓页面预览图。
    var cover: String?
    /// UP 主/频道名（通用视频字段，B 站分支补全）；缺省 nil =「无此信息」，渲染层不得猜（契约 C1/FR2.3）。
    var author: String?
    /// 视频时长（秒，通用视频字段）；缺省 nil（契约 C1/FR2.3）。
    var duration: Int?
    /// 技术栈存量组合胶囊；空 = 非 techStack。
    var combo: [String]
    /// 用户笔记（frontmatter literal block），空 = 无。
    var note: String
    /// 状态四段（详情分段设置；nil = 未设置）。
    var status: ItemStatus?
    /// 正文 markdown（原样保留，不重写）。
    var body: String
    /// 相对根的路径；写入前为空，加载后填充。
    var path: String

    // MARK: 推导

    /// 判重/agent 定位用的规范 key（与 SwiftData 时代 ItemDraft.canonicalKey 同语义）。
    var canonicalKey: String {
        if let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URLNormalizer.key(url)
        }
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "manual/\(type.rawValue)/\(normalizedTitle)"
    }

    /// 时长展示标签（FR5.1 呈现层消费）：`mm:ss`（分钟补零）/ `h:mm:ss`（小时不补零，B 站惯例）；
    /// duration 缺省或非正 → nil——不猜格式（entities：durationSeconds >0）。
    var durationLabel: String? {
        guard let duration, duration > 0 else { return nil }
        let seconds = duration % 60
        let minutes = (duration / 60) % 60
        let hours = duration / 3600
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// 未识别的 frontmatter 键原样保留（agent 可能加自己的键），按原文回写。
    var extra: [FrontmatterExtra]

    init(
        id: String,
        title: String,
        url: String? = nil,
        site: String? = nil,
        type: ItemType,
        tags: [String] = [],
        starred: Bool = false,
        created: Date = .now,
        source: WikiSource = .manual,
        description: String? = nil,
        image: String? = nil,
        cover: String? = nil,
        author: String? = nil,
        duration: Int? = nil,
        combo: [String] = [],
        note: String = "",
        status: ItemStatus? = nil,
        body: String = "",
        path: String = "",
        extra: [FrontmatterExtra] = []
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.site = site
        self.type = type
        self.tags = tags
        self.starred = starred
        self.created = created
        self.source = source
        self.description = description
        self.image = image
        self.cover = cover
        self.author = author
        self.duration = duration
        self.combo = combo
        self.note = note
        self.status = status
        self.body = body
        self.path = path
        self.extra = extra
    }
}

/// 未识别 frontmatter 记录的原样保存形态：整段记录行原样（含键名行），回写时原样放回。
nonisolated struct FrontmatterExtra: Equatable, Sendable {
    var lines: [String]
}

// MARK: - id 推导（与路径无关，agent move 不断链）

nonisolated enum WikiID {
    /// canonicalKey（URLNormalizer.key 或 manual/<type>/<title>）→ 稳定 8 位 id。
    static func derive(from canonicalKey: String) -> String {
        let digest = SHA256.hash(data: Data(canonicalKey.utf8))
        return digest.prefix(4).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - 文件名 slug

nonisolated enum WikiSlug {
    /// 标题 → 文件名片段：保留 a-z0-9 与 CJK 统一表意文字，其余折叠为 '-'，截 40 字符。
    static func make(_ title: String) -> String {
        func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
            switch scalar.value {
            case 0x61 ... 0x7A, 0x30 ... 0x39: true // a-z 0-9（调用前已 lowercased）
            case 0x4E00 ... 0x9FFF, 0x3400 ... 0x4DBF: true // CJK 统一表意文字 + 扩展 A
            default: false
            }
        }
        var result = ""
        var pendingDash = false
        for scalar in title.lowercased().unicodeScalars {
            if isAllowed(scalar) {
                if pendingDash, !result.isEmpty {
                    result.append("-")
                }
                pendingDash = false
                result.unicodeScalars.append(scalar)
            } else {
                pendingDash = true
            }
            if result.count >= 40 {
                break
            }
        }
        while result.hasSuffix("-") {
            result.removeLast()
        }
        return result.isEmpty ? "item" : String(result.prefix(40))
    }

    /// 资料库内相对路径的安全化：拒绝绝对路径与 `..`。
    static func sanitizedDirectory(_ dirRel: String) -> String? {
        let trimmed = dirRel.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { return "" }
        let components = trimmed.split(separator: "/", omittingEmptySubsequences: true)
        guard !components.contains(".."), !components.contains(".") else { return nil }
        return components.joined(separator: "/")
    }
}
