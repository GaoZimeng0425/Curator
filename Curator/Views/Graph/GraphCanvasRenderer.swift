import SwiftUI

// MARK: - 图谱原生 Canvas 绘制器（纯值绘制，配色全部取自 Design.Palette）

//
// 节点 = 文字胶囊（2026-12-02 用户：「节点重点是文字, 而不是数量, 文字应该在也在节点里, 而且比数字大」）：
// 名字写在胶囊里，是节点上最大的一行字；数量是名字后面小一号的灰字。胶囊尺寸由文字决定（WikiGraphLayout.metrics），
// 画布缩放时文字与胶囊一起缩放。

struct GraphRenderState {
    let snapshot: WikiGraphSnapshot
    let positions: [String: CGPoint]
    let metrics: [String: WikiGraphLayout.NodeMetrics]
    let pan: CGSize
    let zoom: CGFloat
    let selectedID: String?
    let hoveredID: String?
    let searchMatchIDs: Set<String>
    let canvasSize: CGSize

    /// 当前有聚焦（悬停优先于选中）时的 1 跳高亮集合
    var activeFocusID: String? {
        hoveredID ?? selectedID
    }

    var highlightedIDs: Set<String> {
        if let focus = activeFocusID {
            return snapshot.neighborhood(of: focus)
        }
        return searchMatchIDs
    }

    var hasDimming: Bool {
        activeFocusID != nil || !searchMatchIDs.isEmpty
    }

    func screenPoint(for world: CGPoint) -> CGPoint {
        CGPoint(
            x: canvasSize.width / 2 + world.x * zoom + pan.width,
            y: canvasSize.height / 2 + world.y * zoom + pan.height
        )
    }

    func worldPoint(for screen: CGPoint) -> CGPoint {
        CGPoint(
            x: (screen.x - canvasSize.width / 2 - pan.width) / max(zoom, 0.01),
            y: (screen.y - canvasSize.height / 2 - pan.height) / max(zoom, 0.01)
        )
    }

    /// 节点胶囊此刻在屏幕上的位置与尺寸
    func frame(of node: WikiGraphNode) -> CGRect? {
        guard let world = positions[node.id], let metrics = metrics[node.id] else { return nil }
        let center = screenPoint(for: world)
        let size = CGSize(width: metrics.size.width * zoom, height: metrics.size.height * zoom)
        return CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    /// 命中测试：点在胶囊上（外扩一点作为热区）；后画的在上层，先判
    func hitTest(screenPoint point: CGPoint) -> WikiGraphNode? {
        for node in snapshot.nodes.reversed() {
            guard let frame = frame(of: node) else { continue }
            if frame.insetBy(dx: -Design.Metrics.graphHitPadding, dy: -Design.Metrics.graphHitPadding).contains(point) {
                return node
            }
        }
        return nil
    }
}

enum GraphCanvasRenderer {
    static func draw(context: inout GraphicsContext, state: GraphRenderState) {
        drawBackdropDots(context: &context, state: state)
        drawEdges(context: &context, state: state)
        drawNodes(context: &context, state: state)
    }

    // MARK: 空间点阵底纹（极轻的参考坐标感，缩放平移跟着走）

    private static func drawBackdropDots(context: inout GraphicsContext, state: GraphRenderState) {
        let step = Design.Metrics.graphBackdropStep * state.zoom
        guard step >= 14 else { return }
        let originX = (state.canvasSize.width / 2 + state.pan.width).truncatingRemainder(dividingBy: step)
        let originY = (state.canvasSize.height / 2 + state.pan.height).truncatingRemainder(dividingBy: step)
        let startX = originX > 0 ? originX - step : originX
        let startY = originY > 0 ? originY - step : originY
        var path = Path()
        var x = startX
        while x < state.canvasSize.width + step {
            var y = startY
            while y < state.canvasSize.height + step {
                path.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                y += step
            }
            x += step
        }
        context.fill(path, with: .color(Design.Palette.inkTertiary.opacity(0.14)))
    }

    // MARK: 连线（从胶囊中心画到胶囊中心，被不透明的胶囊盖住，看起来接在胶囊边上）

    private static func drawEdges(context: inout GraphicsContext, state: GraphRenderState) {
        let focus = state.activeFocusID
        let highlights = state.highlightedIDs
        let hasDim = state.hasDimming

        for edge in state.snapshot.edges {
            guard let wA = state.positions[edge.source], let wB = state.positions[edge.target] else { continue }
            let pA = state.screenPoint(for: wA)
            let pB = state.screenPoint(for: wB)
            let isDirect = focus != nil && (edge.source == focus || edge.target == focus)
            let isSearchHit = focus == nil && highlights.contains(edge.source) && highlights.contains(edge.target)
            let active = isDirect || isSearchHit
            let opacity: Double = if active {
                Design.Palette.graphEdgeHighlightOpacity
            } else if hasDim {
                Design.Palette.graphDimOpacity * 0.65
            } else {
                Design.Palette.graphEdgeOpacity
            }

            let strokeWidth = edgeStrokeWidth(edge: edge, active: active, zoom: state.zoom)
            let color = edgeColor(edge.kind).opacity(opacity)
            let path = curvedPath(from: pA, to: pB)
            if edge.kind == .sameDirectory {
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: strokeWidth, dash: [4, 4]))
            } else {
                context.stroke(path, with: .color(color), lineWidth: strokeWidth)
            }

            if active, let label = edge.label, !label.isEmpty {
                let mid = CGPoint(x: (pA.x + pB.x) / 2, y: (pA.y + pB.y) / 2)
                drawEdgeLabel(context: &context, text: label, at: mid)
            }
        }
    }

    private static func curvedPath(from a: CGPoint, to b: CGPoint) -> Path {
        var path = Path()
        path.move(to: a)
        let dx = b.x - a.x
        let dy = b.y - a.y
        let control = CGPoint(x: (a.x + b.x) / 2 - dy * 0.06, y: (a.y + b.y) / 2 + dx * 0.06)
        path.addQuadCurve(to: b, control: control)
        return path
    }

    /// 高亮连线中点上的小标签（「29 条」「收录于此页」）
    private static func drawEdgeLabel(context: inout GraphicsContext, text: String, at point: CGPoint) {
        let resolved = context.resolve(
            Text(text)
                .font(Design.Font.detailMeta)
                .foregroundStyle(Design.Palette.inkSecondary)
        )
        let size = resolved.measure(in: CGSize(width: Design.Metrics.graphEdgeLabelMaxWidth, height: 20))
        let background = CGRect(
            x: point.x - size.width / 2 - 5,
            y: point.y - size.height / 2 - 2,
            width: size.width + 10,
            height: size.height + 4
        )
        let capsule = Path(roundedRect: background, cornerRadius: background.height / 2)
        context.fill(capsule, with: .color(Design.Palette.surfaceDetail.opacity(0.92)))
        context.stroke(capsule, with: .color(Design.Palette.hairline), lineWidth: 1)
        context.draw(resolved, at: point, anchor: .center)
    }

    // MARK: 节点：文字胶囊

    private static func drawNodes(context: inout GraphicsContext, state: GraphRenderState) {
        let highlights = state.highlightedIDs
        let hasDim = state.hasDimming
        let zoom = state.zoom

        for node in state.snapshot.nodes {
            guard let frame = state.frame(of: node), let metrics = state.metrics[node.id] else { continue }
            let isSelected = state.selectedID == node.id
            let isHovered = state.hoveredID == node.id
            let isHighlighted = !hasDim || highlights.contains(node.id)
            let alpha: Double = isHighlighted ? 1.0 : Design.Palette.graphDimOpacity
            let tint = nodeColor(node.kind)
            let isActive = isSelected || isHovered || node.isCenter
            let capsule = Capsule(style: .continuous).path(in: frame)

            // 光圈：选中 / 中心节点是琥珀实线；展开态是同色虚线
            let haloInset = Design.Metrics.graphNodeHaloInset * zoom
            let halo = Capsule(style: .continuous).path(in: frame.insetBy(dx: -haloInset, dy: -haloInset))
            if isSelected || node.isCenter {
                context.stroke(halo, with: .color(Design.Palette.accent.opacity(0.6 * alpha)), lineWidth: 1.5)
            } else if node.isExpanded {
                context.stroke(halo, with: .color(tint.opacity(0.55 * alpha)), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            }

            // 不透明底垫（栏底色）+ 着色：连线不会透进胶囊、压到文字
            context.fill(capsule, with: .color(Design.Palette.surfaceDetail.opacity(alpha)))
            let fillOpacity = isActive ? Design.Palette.graphNodeActiveFillOpacity : Design.Palette.graphNodeFillOpacity
            context.fill(capsule, with: .color(tint.opacity(fillOpacity * alpha)))

            var stroke = StrokeStyle(lineWidth: isActive ? Design.Palette.graphNodeSelectedStrokeWidth : Design.Palette.graphNodeStrokeWidth)
            if case .gap = node.kind {
                stroke.dash = [4, 3]
            }
            context.stroke(capsule, with: .color((isSelected ? Design.Palette.accent : tint).opacity(0.9 * alpha)), style: stroke)

            // 名字（节点上最大的字）+ 数量（小一号的灰字）
            var x = frame.minX + (metrics.tier.showsCount ? Design.Metrics.graphNodePaddingLeading : Design.Metrics.graphNodeItemPaddingH) * zoom
            if metrics.showsDirectoryDot {
                let diameter = Design.Metrics.graphNodeDirectoryDot * zoom
                let dot = CGRect(x: x, y: frame.midY - diameter / 2, width: diameter, height: diameter)
                context.fill(Path(ellipseIn: dot), with: .color(tint.opacity(alpha)))
                x += (Design.Metrics.graphNodeDirectoryDot + Design.Metrics.graphNodeDotGap) * zoom
            }
            let title = context.resolve(
                Text(node.title)
                    .font(.system(size: metrics.tier.titleSize * zoom, weight: metrics.tier.isTitleEmphasized ? .semibold : .regular))
                    .foregroundStyle(Design.Palette.ink.opacity(alpha))
            )
            context.draw(title, at: CGPoint(x: x, y: frame.midY), anchor: .leading)
            if let count = metrics.count {
                let countText = context.resolve(
                    Text(count)
                        .font(.system(size: WikiGraphLayout.countTextSize * zoom))
                        .monospacedDigit()
                        .foregroundStyle(Design.Palette.inkTertiary.opacity(alpha))
                )
                let countX = x + metrics.titleWidth * zoom + Design.Metrics.graphNodeCountGap * zoom
                context.draw(countText, at: CGPoint(x: countX, y: frame.midY), anchor: .leading)
            }

            // Tab 3：有待处理项的 Wiki 页，右上角一枚红点
            if case .wiki = node.kind, node.issueCount > 0 {
                let radius = 4 * max(zoom, 0.75)
                let badge = CGPoint(x: frame.maxX - radius * 0.9, y: frame.minY + radius * 0.9)
                context.fill(Path(ellipseIn: CGRect(x: badge.x - radius - 1.5, y: badge.y - radius - 1.5, width: radius * 2 + 3, height: radius * 2 + 3)), with: .color(Design.Palette.surfaceDetail.opacity(alpha)))
                context.fill(Path(ellipseIn: CGRect(x: badge.x - radius, y: badge.y - radius, width: radius * 2, height: radius * 2)), with: .color(Design.Palette.danger.opacity(alpha)))
            }
        }
    }

    // MARK: 颜色映射（Design.Palette：目录取侧栏同色、Wiki 页琥珀、盲区红、标签青灰、条目跟所属目录）

    static func nodeColor(_ kind: WikiGraphNode.Kind) -> Color {
        switch kind {
        case let .directory(_, tintIndex):
            Design.Palette.directoryTint(tintIndex)
        case .wiki:
            Design.Palette.accent
        case .gap:
            Design.Palette.danger
        case .tag:
            Design.Palette.scopeGraph
        case let .item(_, tintIndex):
            tintIndex.map(Design.Palette.directoryTint) ?? Design.Palette.inkSecondary
        }
    }

    private static func edgeColor(_ kind: WikiGraphEdge.Kind) -> Color {
        switch kind {
        case .wikiRef, .wikiLink:
            Design.Palette.accent
        case .gapSpan:
            Design.Palette.danger
        case .directoryCross, .tagMatch:
            Design.Palette.scopeGraph
        case .sameDirectory, .expandedMember:
            Design.Palette.inkTertiary
        }
    }

    private static func edgeStrokeWidth(edge: WikiGraphEdge, active: Bool, zoom: CGFloat) -> CGFloat {
        let base: CGFloat = switch edge.kind {
        case .wikiLink: 2.0
        case .wikiRef, .gapSpan, .directoryCross:
            CGFloat(min(1.0 + log2(max(edge.weight, 1.0)) * 0.45, 3.2))
        case .tagMatch: 1.3
        case .sameDirectory, .expandedMember: 1.0
        }
        let scaleBoost = max(0.75, min(zoom, 1.35))
        return (active ? base + 0.8 : base) * scaleBoost
    }
}
