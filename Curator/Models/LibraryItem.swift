import Foundation
import SwiftData

// MARK: - 五类内容枚举

/// 资料库唯一的类型闭集：分区、筛选、必填矩阵都依赖它，改动即破坏性契约变更。
enum ItemType: String, Codable, CaseIterable, Hashable {
    case product
    case techStack
    case designImage
    case article
    case videoLink

    var title: String {
        switch self {
        case .product: "产品"
        case .techStack: "技术栈"
        case .designImage: "设计图"
        case .article: "文章"
        case .videoLink: "视频"
        }
    }

    /// v5 设计规范的类型图标（DESIGN.md「类型图标」节）：侧栏分区/角标/筛选共用一套，
    /// 改这里三处同步变——单一事实源。
    var symbol: String {
        switch self {
        case .product: "square.grid.2x2"
        case .techStack: "chevron.left.forwardslash.chevron.right"
        case .designImage: "photo.on.rectangle"
        case .article: "doc.plaintext"
        case .videoLink: "play.rectangle"
        }
    }
}

/// 条目来源：v0 迁移器写入的条目只能是 report（u6 的消费面，本单元只定义语义）。
enum ItemOrigin: String, Codable, Hashable {
    case manual
    case report
    case `extension`
    case share
}

// MARK: - 构造输入

/// 写路径的统一输入：optionality 承担双重语义——
/// 新建时它参与 BR1.3 必填校验，更新时「未传入 = 保留原值」（BR1.4）。
struct ItemDraft {
    var type: ItemType
    var title: String
    var purpose: String?
    var url: String?
    var capturedAt: Date
    var tags: [String]
    var sourceSite: String?
    var comboItems: [String]?
    var body: String?
    var imageFileRef: String?
    var origin: ItemOrigin

    init(
        type: ItemType,
        title: String,
        purpose: String? = nil,
        url: String? = nil,
        capturedAt: Date = .now,
        tags: [String] = [],
        sourceSite: String? = nil,
        comboItems: [String]? = nil,
        body: String? = nil,
        imageFileRef: String? = nil,
        origin: ItemOrigin = .manual
    ) {
        self.type = type
        self.title = title
        self.purpose = purpose
        self.url = url
        self.capturedAt = capturedAt
        self.tags = tags
        self.sourceSite = sourceSite
        self.comboItems = comboItems
        self.body = body
        self.imageFileRef = imageFileRef
        self.origin = origin
    }
}

extension ItemDraft {
    /// BR1.2 判重的唯一事实：有 URL 走 URLNormalizer 归并语义；
    /// 无 URL（手录技术栈等）用「类型前缀 + 标题规范化」的确定性合成 key，
    /// 否则同名重录会建成两条、用户状态挂不上。
    /// nonisolated：@Model 的 init 在 nonisolated 上下文求 key，推导本身是纯函数。
    nonisolated var canonicalKey: String {
        if let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URLNormalizer.key(url)
        }
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "manual/\(type.rawValue)/\(normalizedTitle)"
    }
}

/// BR1.4 更新请求：内容字段显式传入才覆盖；tags 并集入口 appendTags（只增不减）
/// + v6 详情标签编辑器的整表覆盖入口 replaceTags（DESIGN v6 §1「标签可增删」）；
/// 四个不可变字段（canonicalKey/type/capturedAt/origin）在这里根本没有表达途径——
/// 用类型系统挡住比运行时拒绝更早。
struct ItemChange {
    var title: String?
    var purpose: String?
    var url: String?
    var sourceSite: String?
    var comboItems: [String]?
    var body: String?
    var imageFileRef: String?
    var appendTags: [String] = []
    /// 整表覆盖（增删同径）：详情标签编辑器唯一写面；与 appendTags 同用时后写覆盖。
    var replaceTags: [String]?

    init(
        title: String? = nil,
        purpose: String? = nil,
        url: String? = nil,
        sourceSite: String? = nil,
        comboItems: [String]? = nil,
        body: String? = nil,
        imageFileRef: String? = nil,
        appendTags: [String] = [],
        replaceTags: [String]? = nil
    ) {
        self.title = title
        self.purpose = purpose
        self.url = url
        self.sourceSite = sourceSite
        self.comboItems = comboItems
        self.body = body
        self.imageFileRef = imageFileRef
        self.appendTags = appendTags
        self.replaceTags = replaceTags
    }
}

// MARK: - 持久化实体

/// 五类内容的统一条目——资料库唯一持久化主体。
/// 不可变字段（canonicalKey/type/capturedAt/origin）写后封闭：判重、状态挂载、
/// 迁移幂等全部锚在它们身上，任何更新路径都不许动摇（BR1.4）。
@Model
final class LibraryItem {
    @Attribute(.unique) private(set) var canonicalKey: String
    private(set) var typeRaw: String
    var title: String
    var purpose: String?
    var url: String?
    private(set) var capturedAt: Date
    var tags: [String]
    var sourceSite: String?
    var comboItems: [String]?
    var body: String?
    var imageFileRef: String?
    private(set) var originRaw: String
    /// BR3.1 写入/更新时单条重算的预计算索引——搜索是每按键路径，
    /// 不能在查询时对千条正文现场拼接。
    private(set) var searchText: String

    var type: ItemType {
        // 为什么强解包：typeRaw 只经 ItemType.rawValue 写入，解不开即持久层损坏，
        // 宁可当场崩也不静默归错类（错误归类比崩溃更难排查）。
        ItemType(rawValue: typeRaw)!
    }

    var origin: ItemOrigin {
        ItemOrigin(rawValue: originRaw)!
    }

    init(draft: ItemDraft) {
        canonicalKey = draft.canonicalKey
        typeRaw = draft.type.rawValue
        title = draft.title
        purpose = draft.purpose
        url = draft.url
        capturedAt = draft.capturedAt
        tags = LibraryItem.normalizedTags(draft.tags)
        sourceSite = draft.sourceSite
        comboItems = draft.comboItems
        body = draft.body
        imageFileRef = draft.imageFileRef
        originRaw = draft.origin.rawValue
        searchText = LibraryItem.makeSearchText(
            title: draft.title, purpose: draft.purpose,
            tags: draft.tags, url: draft.url, body: draft.body
        )
    }

    /// BR1.4 更新语义的落点：显式传入才覆盖，tags 并集只增不减，
    /// 有实际变化才重算 searchText（无变化返回 false，调用方可省一次持久化）。
    @discardableResult
    func apply(_ change: ItemChange) -> Bool {
        var changed = false
        if let newTitle = change.title, newTitle != title {
            title = newTitle
            changed = true
        }
        if let newPurpose = change.purpose, newPurpose != purpose {
            purpose = newPurpose
            changed = true
        }
        if let newURL = change.url, newURL != url {
            url = newURL
            changed = true
        }
        if let newSourceSite = change.sourceSite, newSourceSite != sourceSite {
            sourceSite = newSourceSite
            changed = true
        }
        if let newComboItems = change.comboItems, newComboItems != comboItems {
            comboItems = newComboItems
            changed = true
        }
        if let newBody = change.body, newBody != body {
            body = newBody
            changed = true
        }
        if let newImageFileRef = change.imageFileRef, newImageFileRef != imageFileRef {
            imageFileRef = newImageFileRef
            changed = true
        }
        if !change.appendTags.isEmpty {
            let merged = LibraryItem.normalizedTags(tags + change.appendTags)
            if merged != tags {
                tags = merged
                changed = true
            }
        }
        if let replacement = change.replaceTags {
            let normalized = LibraryItem.normalizedTags(replacement)
            if normalized != tags {
                tags = normalized
                changed = true
            }
        }
        if changed {
            searchText = LibraryItem.makeSearchText(
                title: title, purpose: purpose, tags: tags, url: url, body: body
            )
        }
        return changed
    }

    /// searchText = title + purpose + tags + url + body 的小写拼接（Q1=A 正文入索引）。
    static func makeSearchText(
        title: String, purpose: String?, tags: [String], url: String?, body: String?
    ) -> String {
        var parts: [String] = [title]
        if let purpose {
            parts.append(purpose)
        }
        if !tags.isEmpty {
            parts.append(tags.joined(separator: " "))
        }
        if let url {
            parts.append(url)
        }
        if let body {
            parts.append(body)
        }
        return parts.joined(separator: "\n").lowercased()
    }

    /// tags 全库统一命名空间下的稳定形态：去空白、去重、保首见顺序（BR1.5）。
    static func normalizedTags(_ tags: [String]) -> [String] {
        var seen: Set<String> = []
        return tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

// MARK: - 写入校验

/// BR1.3 类型必填矩阵——所有写路径（收录/迁移/调试注入）共用的唯一校验点。
/// 拒绝发生在进容器之前，库里永远不会留半成品条目。
enum LibraryItemValidation {
    static func missingRequiredFields(_ draft: ItemDraft) -> [String] {
        var missing: [String] = []
        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            missing.append("title")
        }
        switch draft.type {
        case .product, .article, .videoLink:
            if trimmedOrNil(draft.url) == nil {
                missing.append("url")
            }
        case .designImage:
            if trimmedOrNil(draft.imageFileRef) == nil {
                missing.append("imageFileRef")
            }
        case .techStack:
            break // title 已在全局校验；comboItems 允许空起步
        }
        return missing
    }

    static func hasMissingRequiredFields(_ draft: ItemDraft) -> Bool {
        !missingRequiredFields(draft).isEmpty
    }

    private static func trimmedOrNil(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - 查询输入投影

/// 查询层输入的内存投影（非持久化）：条目集与 marks 键集互相独立——
/// 弱挂载语义下 mark 的 key 可以指向尚不存在的条目（BR2.1）。
struct LibrarySnapshot {
    let entries: [LibraryItem]
    let marks: [String: UserMark]
}
