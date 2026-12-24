import AppKit
import CoreGraphics
import Foundation

// MARK: - 图谱节点尺寸与确定性快速收敛力导向布局（纯函数；算完即定住，不持续飘动）

//
// 2026-12-02 用户：「我希望节点重点是文字, 而不是数量, 文字应该在也在节点里, 而且比数字大」——
// 节点 = 胶囊：名字写在胶囊里（最大的一行字），数量是名字后面小一号的灰字；
// 胶囊的宽高跟着文字走（实测系统字体宽度 + 内边距），不随条目数变化。首版「圆球 + 对数半径 + 球心数字」已撤。
// 布局：进入或切换 tab 时几毫秒内算好坐标并稳稳停住，不做持续晃动的物理循环；
// 用户亲手拖拽某个节点时，只对直接相连的邻居做轻微局部让位。

nonisolated enum WikiGraphLayout {
    // MARK: 布局

    private static let fallbackSize = CGSize(width: 96, height: 28)

    /// 迭代里的一条边弹簧（两端用节点下标）
    private struct Spring {
        let source: Int
        let target: Int
        let ideal: CGFloat
        let strength: CGFloat
    }

    /// 一次性计算整张图的稳定坐标；相同输入恒定产出相同坐标（确定性种子，不随机乱跳）
    static func compute(snapshot: WikiGraphSnapshot, metrics: [String: NodeMetrics]) -> [String: CGPoint] {
        guard !snapshot.isEmpty else { return [:] }
        var pos = initialPositions(snapshot: snapshot, metrics: metrics)
        let count = snapshot.nodes.count
        guard count > 1 else { return pos }

        // 迭代里只碰数组（下标 = 节点次序），不反复哈希字符串键
        let ids = snapshot.nodes.map(\.id)
        let indexOf = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        var points: [CGPoint] = ids.map { pos[$0] ?? .zero }
        let sizes: [CGSize] = ids.map { metrics[$0]?.size ?? fallbackSize }
        let isFixed: [Bool] = snapshot.nodes.map(\.isCenter)
        let gravities: [CGFloat] = snapshot.nodes.map { node in
            switch node.kind {
            case .wiki, .gap: 0.03
            case .directory: 0.022
            case .tag: 0.02
            case .item: 0.012
            }
        }
        let springs = snapshot.edges.compactMap { edge -> Spring? in
            guard let source = indexOf[edge.source], let target = indexOf[edge.target] else { return nil }
            return Spring(
                source: source,
                target: target,
                ideal: idealLength(for: edge),
                strength: edge.kind == .expandedMember ? 0.1 : 0.16
            )
        }
        let iterations = count > 80 ? 85 : 115
        let repulsion: CGFloat = count > 60 ? 16 : 22
        let overlapPush: CGFloat = 160
        var forces = [CGVector](repeating: .zero, count: count)

        for step in 0 ..< iterations {
            let cooling = CGFloat(1.0 - Double(step) / Double(iterations + 12))
            let maxStep = max(2.0, 24.0 * cooling)
            for i in 0 ..< count {
                forces[i] = .zero
            }

            // 1. 两两排斥：按两个胶囊各自的宽高把距离归一化——归一化距离 1 = 刚好碰到净空线；
            //    胶囊是横长的，所以左右方向要隔得比上下方向更开
            for i in 0 ..< count {
                for j in (i + 1) ..< count {
                    var dx = points[i].x - points[j].x
                    var dy = points[i].y - points[j].y
                    if abs(dx) < 0.5, abs(dy) < 0.5 {
                        let angle = stableAngle(seed: ids[i] + ids[j])
                        dx = cos(angle)
                        dy = sin(angle)
                    }
                    let reachX = (sizes[i].width + sizes[j].width) / 2 + Design.Metrics.graphNodeClearanceH
                    let reachY = (sizes[i].height + sizes[j].height) / 2 + Design.Metrics.graphNodeClearanceV
                    let nx = dx / reachX
                    let ny = dy / reachY
                    let distance = max(sqrt(nx * nx + ny * ny), 0.001)
                    var push = repulsion / (distance * distance * distance)
                    if distance < 1 {
                        push += (1 - distance) * overlapPush
                    }
                    let fx = nx / distance * push
                    let fy = ny / distance * push
                    forces[i].dx += fx
                    forces[i].dy += fy
                    forces[j].dx -= fx
                    forces[j].dy -= fy
                }
            }

            // 2. 边弹簧引力
            for spring in springs {
                let dx = points[spring.target].x - points[spring.source].x
                let dy = points[spring.target].y - points[spring.source].y
                let dist = max(sqrt(dx * dx + dy * dy), 1)
                let pull = (dist - spring.ideal) * spring.strength
                let fx = dx / dist * pull
                let fy = dy / dist * pull
                forces[spring.source].dx += fx
                forces[spring.source].dy += fy
                forces[spring.target].dx -= fx
                forces[spring.target].dy -= fy
            }

            // 3. 轻中心引力（拉住无边或弱连节点，避免漂出视野）+ 4. 阻尼步进（中心节点钉住不动）
            for i in 0 ..< count where !isFixed[i] {
                let dx = forces[i].dx - points[i].x * gravities[i]
                let dy = forces[i].dy - points[i].y * gravities[i]
                let mag = sqrt(dx * dx + dy * dy)
                guard mag > 0.01 else { continue }
                let scale = min(mag, maxStep) / mag
                points[i] = CGPoint(x: points[i].x + dx * scale, y: points[i].y + dy * scale)
            }
        }

        separateOverlapping(points: &points, sizes: sizes, isFixed: isFixed)

        for (i, id) in ids.enumerated() {
            pos[id] = points[i]
        }
        let locked = Set(ids.enumerated().filter { isFixed[$0.offset] }.map(\.element))
        return recenter(pos, locked: locked)
    }

    /// 收尾的纯分离：把归一化距离还不到 1（净空线）的胶囊对推开——不带弹簧与引力，
    /// 不管力导向收敛到哪一步，胶囊都不会叠在一起
    private static func separateOverlapping(points: inout [CGPoint], sizes: [CGSize], isFixed: [Bool]) {
        let passes = 90
        let count = points.count
        for pass in 0 ..< passes {
            let strength = CGFloat(0.6 * (1.0 - Double(pass) / Double(passes)) + 0.1)
            var moved = false
            for i in 0 ..< count {
                for j in (i + 1) ..< count where !(isFixed[i] && isFixed[j]) {
                    var dx = points[i].x - points[j].x
                    var dy = points[i].y - points[j].y
                    if abs(dx) < 0.5, abs(dy) < 0.5 {
                        let angle = stableAngle(seed: "\(i)-\(j)")
                        dx = cos(angle)
                        dy = sin(angle)
                    }
                    let reachX = (sizes[i].width + sizes[j].width) / 2 + Design.Metrics.graphNodeClearanceH
                    let reachY = (sizes[i].height + sizes[j].height) / 2 + Design.Metrics.graphNodeClearanceV
                    let nx = dx / reachX
                    let ny = dy / reachY
                    let distance = max(sqrt(nx * nx + ny * ny), 0.001)
                    guard distance < 1 else { continue }
                    // 归一化空间里的位移换回世界坐标：横向乘 reachX、纵向乘 reachY
                    let share = (1 - distance) * strength / distance
                    let moveX = nx * share * reachX
                    let moveY = ny * share * reachY
                    switch (isFixed[i], isFixed[j]) {
                    case (false, false):
                        points[i] = CGPoint(x: points[i].x + moveX / 2, y: points[i].y + moveY / 2)
                        points[j] = CGPoint(x: points[j].x - moveX / 2, y: points[j].y - moveY / 2)
                    case (false, true):
                        points[i] = CGPoint(x: points[i].x + moveX, y: points[i].y + moveY)
                    case (true, false):
                        points[j] = CGPoint(x: points[j].x - moveX, y: points[j].y - moveY)
                    case (true, true):
                        continue
                    }
                    moved = true
                }
            }
            if !moved {
                break
            }
        }
    }

    /// 拖拽单个节点时，让直接相邻的节点轻轻跟移一点，保持自然手感
    static func relaxAround(
        draggedID: String,
        to targetPosition: CGPoint,
        positions: inout [String: CGPoint],
        snapshot: WikiGraphSnapshot
    ) {
        let old = positions[draggedID] ?? targetPosition
        let deltaX = targetPosition.x - old.x
        let deltaY = targetPosition.y - old.y
        positions[draggedID] = targetPosition
        guard abs(deltaX) + abs(deltaY) > 0.1 else { return }

        let neighbors = snapshot.neighborhood(of: draggedID)
        for id in neighbors where id != draggedID {
            guard let point = positions[id] else { continue }
            positions[id] = CGPoint(x: point.x + deltaX * 0.12, y: point.y + deltaY * 0.12)
        }
    }

    /// 全部胶囊的包围盒（四周留 viewportMargin），供「适应视野」自动算缩放与平移
    static func boundingBox(
        positions: [String: CGPoint],
        snapshot: WikiGraphSnapshot,
        metrics: [String: NodeMetrics]
    ) -> CGRect {
        guard !positions.isEmpty else { return CGRect(x: -200, y: -150, width: 400, height: 300) }
        var minX = CGFloat.infinity
        var maxX = -CGFloat.infinity
        var minY = CGFloat.infinity
        var maxY = -CGFloat.infinity
        let margin = Design.Metrics.graphViewportMargin
        for node in snapshot.nodes {
            guard let point = positions[node.id] else { continue }
            let half = (metrics[node.id]?.size ?? fallbackSize).applying(CGAffineTransform(scaleX: 0.5, y: 0.5))
            minX = min(minX, point.x - half.width - margin)
            maxX = max(maxX, point.x + half.width + margin)
            minY = min(minY, point.y - half.height - margin)
            maxY = max(maxY, point.y + half.height + margin)
        }
        return CGRect(x: minX, y: minY, width: max(maxX - minX, 160), height: max(maxY - minY, 120))
    }

    // MARK: 初始排布（椭圆环：胶囊横长，椭圆比正圆省高度）

    private static func initialPositions(snapshot: WikiGraphSnapshot, metrics: [String: NodeMetrics]) -> [String: CGPoint] {
        var pos: [String: CGPoint] = [:]
        var centers: [WikiGraphNode] = []
        var wikis: [WikiGraphNode] = []
        var gaps: [WikiGraphNode] = []
        var dirs: [WikiGraphNode] = []
        var tags: [WikiGraphNode] = []
        var items: [WikiGraphNode] = []

        for node in snapshot.nodes {
            if node.isCenter {
                centers.append(node)
                continue
            }
            switch node.kind {
            case .wiki: wikis.append(node)
            case .gap: gaps.append(node)
            case .directory: dirs.append(node)
            case .tag: tags.append(node)
            case .item: items.append(node)
            }
        }

        for center in centers {
            pos[center.id] = .zero
        }
        if wikis.count == 1, centers.isEmpty {
            pos[wikis[0].id] = .zero
        } else {
            placeEllipse(wikis, radiusX: 150, radiusY: 95, offset: -CGFloat.pi / 2, into: &pos)
        }
        placeEllipse(gaps, radiusX: 340, radiusY: 200, offset: -CGFloat.pi / 4, into: &pos)
        if gaps.isEmpty {
            placeEllipse(dirs, radiusX: 270, radiusY: 170, offset: 0, into: &pos)
        } else {
            placeEllipse(dirs, radiusX: 540, radiusY: 310, offset: 0, into: &pos)
        }
        placeEllipse(tags, radiusX: 470, radiusY: 265, offset: CGFloat.pi / 16, into: &pos)

        // 展开或探索出来的条目：绕着父节点一圈圈往外排
        let parentByItem = Dictionary(
            snapshot.edges.compactMap { edge -> (String, String)? in
                if edge.target.hasPrefix("item:"), pos[edge.source] != nil {
                    return (edge.target, edge.source)
                }
                return nil
            },
            uniquingKeysWith: { first, _ in first }
        )
        var unparented: [WikiGraphNode] = []
        var grouped: [String: [WikiGraphNode]] = [:]
        for item in items {
            if let parent = parentByItem[item.id] {
                grouped[parent, default: []].append(item)
            } else {
                unparented.append(item)
            }
        }
        for (parentID, children) in grouped.sorted(by: { $0.key < $1.key }) {
            placeChildren(children, around: pos[parentID] ?? .zero, metrics: metrics, into: &pos)
        }
        placeEllipse(unparented, radiusX: 300, radiusY: 200, offset: 0.3, into: &pos)
        return pos
    }

    /// 条目绕父节点排成同心椭圆环（横轴 ≈ 2.4 × 竖轴，贴着胶囊横长的形状）：
    /// 每圈的个数按「环顶相邻两个胶囊的净空」算，排满一圈往外再来一圈
    private static func placeChildren(
        _ children: [WikiGraphNode],
        around anchor: CGPoint,
        metrics: [String: NodeMetrics],
        into pos: inout [String: CGPoint]
    ) {
        guard !children.isEmpty else { return }
        let aspect: CGFloat = 2.4
        let firstMinor: CGFloat = 78
        let minorStep = Design.Metrics.graphNodeHeightItem + Design.Metrics.graphNodeClearanceV
        let averageWidth = children.reduce(CGFloat(0)) { $0 + (metrics[$1.id]?.size.width ?? fallbackSize.width) } / CGFloat(children.count)
        let needed = averageWidth + Design.Metrics.graphNodeClearanceH + 8

        var ring = 0
        var capacity = 0
        var placed = 0
        for child in children {
            if placed >= capacity {
                ring += 1
                placed = 0
                let radiusY = firstMinor + CGFloat(ring - 1) * minorStep
                capacity = max(1, Int((2 * CGFloat.pi * radiusY * aspect) / needed))
            }
            let radiusY = firstMinor + CGFloat(ring - 1) * minorStep
            let radiusX = radiusY * aspect
            let angle = -CGFloat.pi / 2 + (2 * CGFloat.pi / CGFloat(capacity)) * CGFloat(placed)
            pos[child.id] = CGPoint(x: anchor.x + cos(angle) * radiusX, y: anchor.y + sin(angle) * radiusY)
            placed += 1
        }
    }

    private static func placeEllipse(
        _ nodes: [WikiGraphNode],
        radiusX: CGFloat,
        radiusY: CGFloat,
        offset: CGFloat,
        into pos: inout [String: CGPoint]
    ) {
        guard !nodes.isEmpty else { return }
        let step = (2 * CGFloat.pi) / CGFloat(nodes.count)
        for (index, node) in nodes.enumerated() {
            let angle = offset + step * CGFloat(index)
            pos[node.id] = CGPoint(x: cos(angle) * radiusX, y: sin(angle) * radiusY)
        }
    }

    private static func idealLength(for edge: WikiGraphEdge) -> CGFloat {
        switch edge.kind {
        case .expandedMember: 120
        case .wikiLink: 150
        case .wikiRef: 150
        case .tagMatch: 170
        case .sameDirectory: 150
        case .directoryCross: 170
        case .gapSpan: 170
        }
    }

    private static func recenter(_ pos: [String: CGPoint], locked: Set<String>) -> [String: CGPoint] {
        guard locked.isEmpty, !pos.isEmpty else { return pos }
        var sumX: CGFloat = 0
        var sumY: CGFloat = 0
        for point in pos.values {
            sumX += point.x
            sumY += point.y
        }
        let cx = sumX / CGFloat(pos.count)
        let cy = sumY / CGFloat(pos.count)
        return pos.mapValues { CGPoint(x: $0.x - cx, y: $0.y - cy) }
    }

    /// 稳定确定性角度（FNV-1a），保证每次构图不随进程随机种子跳动
    private static func stableAngle(seed: String) -> CGFloat {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return CGFloat(hash % 3600) * (2 * CGFloat.pi / 3600.0)
    }
}
