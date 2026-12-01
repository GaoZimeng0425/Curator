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

    /// 类型图标：侧栏分区、角标、筛选共用一套，改这里同步变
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
