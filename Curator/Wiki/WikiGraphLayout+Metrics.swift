import AppKit
import CoreGraphics
import Foundation

// MARK: - 图谱节点的文字与胶囊尺寸（WikiGraphLayout 的尺寸部分；布局在 WikiGraphLayout.swift）

//
// 2026-12-02 用户：「我希望节点重点是文字, 而不是数量, 文字应该在也在节点里, 而且比数字大」——
// 节点 = 胶囊：名字写在胶囊里（最大的一行字），数量是名字后面小一号的灰字；
// 胶囊的宽高跟着文字走（实测系统字体宽度 + 内边距），不随条目数变化。首版「圆球 + 对数半径 + 球心数字」已撤。

nonisolated extension WikiGraphLayout {
    /// 节点里名字的档位：只看节点种类（目录 / Wiki 页 / 盲区 → 主题标签 → 条目），与数量无关。
    /// 字号取 requirements §5.0 P3 的既有字阶：15 / 13 / 12（Design.Font.rowTitle / cardTitle / cardSummary）
    enum Tier: Equatable, Sendable {
        case primary
        case secondary
        case item
        /// 关联探索的中心条目
        case itemCenter

        var titleSize: CGFloat {
            switch self {
            case .primary: 15
            case .secondary, .itemCenter: 13
            case .item: 12
            }
        }

        var isTitleEmphasized: Bool {
            self != .item
        }

        var height: CGFloat {
            switch self {
            case .primary: Design.Metrics.graphNodeHeightPrimary
            case .secondary: Design.Metrics.graphNodeHeightSecondary
            case .item: Design.Metrics.graphNodeHeightItem
            case .itemCenter: Design.Metrics.graphNodeHeightItemCenter
            }
        }

        /// 名字后面带不带数量（条目没有）
        var showsCount: Bool {
            self == .primary || self == .secondary
        }
    }

    /// 数量文字的字号（比名字小，永远是配角）
    static let countTextSize: CGFloat = 11

    /// 一个节点的文字与胶囊尺寸（世界坐标 pt，未乘缩放）
    struct NodeMetrics: Equatable, Sendable {
        let tier: Tier
        let titleWidth: CGFloat
        let count: String?
        let countWidth: CGFloat
        let showsDirectoryDot: Bool

        /// 胶囊尺寸：内边距 + 名字（+ 目录色点）（+ 间距 + 数量）
        var size: CGSize {
            let horizontal = tier.showsCount
                ? (Design.Metrics.graphNodePaddingLeading, Design.Metrics.graphNodePaddingTrailing)
                : (Design.Metrics.graphNodeItemPaddingH, Design.Metrics.graphNodeItemPaddingH)
            var width = horizontal.0 + titleWidth + horizontal.1
            if showsDirectoryDot {
                width += Design.Metrics.graphNodeDirectoryDot + Design.Metrics.graphNodeDotGap
            }
            if count != nil {
                width += Design.Metrics.graphNodeCountGap + countWidth
            }
            return CGSize(width: ceil(width), height: tier.height)
        }
    }

    static func tier(for node: WikiGraphNode) -> Tier {
        switch node.kind {
        case .directory, .wiki, .gap:
            .primary
        case .tag:
            .secondary
        case .item:
            node.isCenter ? .itemCenter : .item
        }
    }

    /// 名字后面的数量文字
    static func countText(for node: WikiGraphNode) -> String? {
        switch node.kind {
        case .directory, .tag, .gap:
            "\(node.weight) 条"
        case .wiki:
            "引用 \(node.weight) 条"
        case .item:
            nil
        }
    }

    static func metrics(for node: WikiGraphNode) -> NodeMetrics {
        let tier = tier(for: node)
        let count = tier.showsCount ? countText(for: node) : nil
        var showsDirectoryDot = false
        if case let .item(_, tintIndex) = node.kind {
            showsDirectoryDot = tintIndex != nil
        }
        return NodeMetrics(
            tier: tier,
            titleWidth: measure(node.title, size: tier.titleSize, emphasized: tier.isTitleEmphasized),
            count: count,
            countWidth: count.map { measure($0, size: countTextSize, emphasized: false, monospacedDigit: true) } ?? 0,
            showsDirectoryDot: showsDirectoryDot
        )
    }

    /// 一张图里全部节点的尺寸；构图前算一次，布局与画布共用同一份
    static func metrics(for nodes: [WikiGraphNode]) -> [String: NodeMetrics] {
        Dictionary(nodes.map { ($0.id, metrics(for: $0)) }, uniquingKeysWith: { first, _ in first })
    }

    /// 实测系统字体宽度：与画布里 Text(.system(size:weight:)) 排的是同一套字，胶囊刚好包住文字
    static func measure(_ text: String, size: CGFloat, emphasized: Bool, monospacedDigit: Bool = false) -> CGFloat {
        let weight: NSFont.Weight = emphasized ? .semibold : .regular
        let font = monospacedDigit
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        return ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width)
    }
}
