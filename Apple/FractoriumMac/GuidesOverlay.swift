import FractoriumCore
import SwiftUI

struct GuidesOverlay: View {
    let xforms: [Xform]
    let selected: Int
    let kind: AffineKind
    let mapping: CanvasMapping
    let editing: TransformEditing?

    @State private var dragStart: AffineTriangle?

    var body: some View {
        ZStack {
            Canvas { context, _ in draw(in: &context) }
                .allowsHitTesting(false)
            if let triangle = selectedTriangle {
                body(of: triangle)
                ForEach(AffineTriangle.Vertex.allCases, id: \.self) { vertex in
                    handle(vertex, at: mapping.screenPoint(forWorld: triangle.point(vertex)), triangle: triangle)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Transform guides")
    }

    private var selectedTriangle: AffineTriangle? {
        xforms.indices.contains(selected) ? AffineTriangle(xforms[selected].affine(kind)) : nil
    }

    private func draw(in context: inout GraphicsContext) {
        drawAxes(in: &context)
        for (index, xform) in xforms.enumerated() where index != selected {
            context.stroke(path(for: AffineTriangle(xform.affine(kind))), with: .color(.white.opacity(0.3)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        if let triangle = selectedTriangle {
            let outline = path(for: triangle)
            context.fill(outline, with: .color(.accentColor.opacity(0.15)))
            context.stroke(outline, with: .color(.accentColor), lineWidth: 1.5)
        }
    }

    private func drawAxes(in context: inout GraphicsContext) {
        let origin = mapping.screenPoint(forWorld: .zero)
        let extent = 10_000.0
        var axes = Path()
        axes.move(to: CGPoint(x: origin.x - extent, y: origin.y))
        axes.addLine(to: CGPoint(x: origin.x + extent, y: origin.y))
        axes.move(to: CGPoint(x: origin.x, y: origin.y - extent))
        axes.addLine(to: CGPoint(x: origin.x, y: origin.y + extent))
        context.stroke(axes, with: .color(.white.opacity(0.12)), lineWidth: 1)
    }

    private func path(for triangle: AffineTriangle) -> Path {
        Path { path in
            path.move(to: mapping.screenPoint(forWorld: triangle.origin))
            path.addLine(to: mapping.screenPoint(forWorld: triangle.xAxis))
            path.addLine(to: mapping.screenPoint(forWorld: triangle.yAxis))
            path.closeSubpath()
        }
    }

    private func body(of triangle: AffineTriangle) -> some View {
        path(for: triangle)
            .fill(Color.white.opacity(0.001))
            .contentShape(path(for: triangle))
            .highPriorityGesture(moveGesture(triangle))
            .pointerStyle(.grabIdle)
            .help("Drag to move the transform")
            .accessibilityLabel("Transform \(selected + 1) triangle")
    }

    private func moveGesture(_ triangle: AffineTriangle) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(CanvasView.coordinateSpace))
            .onChanged { drag in
                let start = dragStart ?? triangle
                dragStart = start
                let from = mapping.worldPoint(forScreen: drag.startLocation), to = mapping.worldPoint(forScreen: drag.location)
                let moved = start.translated(by: CGPoint(x: to.x - from.x, y: to.y - from.y))
                editing?.live { $0.setAffine(moved.affine, kind: kind, xform: selected) }
            }
            .onEnded { _ in finishDrag() }
    }

    private func finishDrag() {
        if let start = dragStart {
            editing?.commit("Move Transform") { $0.setAffine(start.affine, kind: kind, xform: selected) }
        }
        dragStart = nil
    }

    private func handle(_ vertex: AffineTriangle.Vertex, at point: CGPoint, triangle: AffineTriangle) -> some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.8)).overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 1.5))
            Text(vertex.label).font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: 18, height: 18)
        .contentShape(Circle().inset(by: -6))
        .position(point)
        .highPriorityGesture(dragGesture(vertex, from: point, triangle: triangle))
        .accessibilityLabel("Transform \(vertex.label) point")
    }

    private func dragGesture(_ vertex: AffineTriangle.Vertex, from point: CGPoint, triangle: AffineTriangle) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(CanvasView.coordinateSpace))
            .onChanged { drag in
                let start = dragStart ?? triangle
                dragStart = start
                let moved = start.moving(vertex, to: mapping.worldPoint(forScreen: drag.location))
                editing?.live { $0.setAffine(moved.affine, kind: kind, xform: selected) }
            }
            .onEnded { _ in finishDrag() }
    }
}
