import AppKit
import SwiftUI

// MARK: - 图谱原生交互画布（SwiftUI Canvas + 拖拽/缩放/滚轮/单击选中/双击展开或换中心）

struct GraphCanvasView: View {
    let snapshot: WikiGraphSnapshot
    /// 每个节点胶囊的文字与尺寸（构图时算好，布局与绘制共用）
    let metrics: [String: WikiGraphLayout.NodeMetrics]
    @Binding var positions: [String: CGPoint]
    @Binding var pan: CGSize
    @Binding var zoom: CGFloat
    @Binding var selectedID: String?
    let searchMatchIDs: Set<String>
    let onDoubleClick: (WikiGraphNode) -> Void

    @State private var canvasSize: CGSize = .zero
    @State private var hoveredID: String?
    @State private var pointerInside = false
    @State private var pointerLocation: CGPoint = .zero
    @State private var draggedNodeID: String?
    @State private var dragStartPan: CGSize?
    @State private var zoomBase: CGFloat?
    @State private var lastTapNodeID: String?
    @State private var lastTapDate: Date = .distantPast
    @State private var scrollMonitor: Any?

    private var renderState: GraphRenderState {
        GraphRenderState(
            snapshot: snapshot,
            positions: positions,
            metrics: metrics,
            pan: pan,
            zoom: zoom,
            selectedID: selectedID,
            hoveredID: hoveredID,
            searchMatchIDs: searchMatchIDs,
            canvasSize: canvasSize
        )
    }

    var body: some View {
        Canvas { context, size in
            let state = GraphRenderState(
                snapshot: snapshot,
                positions: positions,
                metrics: metrics,
                pan: pan,
                zoom: zoom,
                selectedID: selectedID,
                hoveredID: hoveredID,
                searchMatchIDs: searchMatchIDs,
                canvasSize: size
            )
            GraphCanvasRenderer.draw(context: &context, state: state)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { canvasSize = $0 }
        .onContinuousHover { phase in
            switch phase {
            case let .active(location):
                pointerInside = true
                pointerLocation = location
                if draggedNodeID == nil {
                    hoveredID = renderState.hitTest(screenPoint: location)?.id
                }
            case .ended:
                pointerInside = false
                if draggedNodeID == nil {
                    hoveredID = nil
                }
            }
        }
        .gesture(dragOrTapGesture)
        .simultaneousGesture(magnifyGesture)
        .onAppear { installScrollMonitor() }
        .onDisappear { removeScrollMonitor() }
        .accessibilityIdentifier("wiki-graph-canvas")
    }

    // MARK: 拖拽（节点拖拽微调 / 画布平移）与单击、双击

    private var dragOrTapGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let dist = hypot(value.translation.width, value.translation.height)
                if dragStartPan == nil, draggedNodeID == nil {
                    if let hit = renderState.hitTest(screenPoint: value.startLocation) {
                        draggedNodeID = hit.id
                    } else {
                        dragStartPan = pan
                    }
                }
                guard dist > 3 else { return }
                if let nodeID = draggedNodeID {
                    let targetWorld = renderState.worldPoint(for: value.location)
                    WikiGraphLayout.relaxAround(
                        draggedID: nodeID,
                        to: targetWorld,
                        positions: &positions,
                        snapshot: snapshot
                    )
                } else if let start = dragStartPan {
                    pan = CGSize(
                        width: start.width + value.translation.width,
                        height: start.height + value.translation.height
                    )
                }
            }
            .onEnded { value in
                let dist = hypot(value.translation.width, value.translation.height)
                if dist <= 4 {
                    handleTap(at: value.location)
                }
                draggedNodeID = nil
                dragStartPan = nil
            }
    }

    private func handleTap(at location: CGPoint) {
        guard let hit = renderState.hitTest(screenPoint: location) else {
            selectedID = nil
            lastTapNodeID = nil
            return
        }
        let now = Date()
        if lastTapNodeID == hit.id, now.timeIntervalSince(lastTapDate) <= 0.32 {
            lastTapNodeID = nil
            onDoubleClick(hit)
        } else {
            selectedID = hit.id
            lastTapNodeID = hit.id
            lastTapDate = now
        }
    }

    // MARK: 捏合缩放

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let base = zoomBase ?? zoom
                if zoomBase == nil {
                    zoomBase = base
                }
                let next = clampedZoom(base * value.magnification)
                applyZoom(next, anchor: pointerInside ? pointerLocation : CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2))
            }
            .onEnded { _ in
                zoomBase = nil
            }
    }

    // MARK: macOS 滚轮缩放 / 触控板双指平移

    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard pointerInside, canvasSize.width > 0 else { return event }
            let isCommandZoom = event.modifierFlags.contains(.command)
            if !event.hasPreciseScrollingDeltas || isCommandZoom {
                let delta = event.scrollingDeltaY
                guard abs(delta) > 0.01 else { return nil }
                let factor = exp(delta * (event.hasPreciseScrollingDeltas ? 0.008 : 0.04))
                applyZoom(clampedZoom(zoom * factor), anchor: pointerLocation)
            } else {
                pan = CGSize(
                    width: pan.width + event.scrollingDeltaX,
                    height: pan.height + event.scrollingDeltaY
                )
            }
            return nil
        }
    }

    private func removeScrollMonitor() {
        if let monitor = scrollMonitor {
            NSEvent.removeMonitor(monitor)
            scrollMonitor = nil
        }
    }

    private func applyZoom(_ newZoom: CGFloat, anchor: CGPoint) {
        guard abs(newZoom - zoom) > 0.0005 else { return }
        let worldAtAnchor = renderState.worldPoint(for: anchor)
        zoom = newZoom
        pan = CGSize(
            width: anchor.x - canvasSize.width / 2 - worldAtAnchor.x * newZoom,
            height: anchor.y - canvasSize.height / 2 - worldAtAnchor.y * newZoom
        )
    }

    private func clampedZoom(_ value: CGFloat) -> CGFloat {
        min(max(value, Design.Metrics.graphZoomMin), Design.Metrics.graphZoomMax)
    }
}
