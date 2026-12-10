import FractoriumCore
import SwiftUI

struct CurvesEditor: View {
    let flame: Flame
    let onLive: (Flame) -> Void
    let onCommit: (_ before: Flame, _ actionName: String) -> Void
    let onReplace: (_ flame: Flame, _ actionName: String) -> Void

    @State private var channel: CurveChannel = .overall

    var body: some View {
        InspectorSection(title: "Curves", accessory: { resetButton }) {
            Picker("Channel", selection: $channel) {
                ForEach(CurveChannel.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            CurveCanvas(points: flame.curvePoints(channel), color: color(for: channel)) { phase, points in
                update(phase, points: points)
            }
            .frame(height: 180)
        }
    }

    @ViewBuilder private var resetButton: some View {
        if !CurveEditing.isDefault(flame.curvePoints(channel)) {
            Button("Reset") {
                var reset = flame
                reset.resetCurves(channel)
                onReplace(reset, "Reset \(channel.label) Curve")
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
    }

    private func update(_ phase: CurveCanvas.Phase, points: [CGPoint]) {
        var updated = flame
        updated.setCurvePoints(points, channel: channel)
        onLive(updated)
        if case .ended(let before) = phase {
            var original = flame
            original.setCurvePoints(before, channel: channel)
            onCommit(original, "\(channel.label) Curve")
        }
    }

    private func color(for channel: CurveChannel) -> Color {
        switch channel {
        case .overall: .white
        case .red: .red
        case .green: .green
        case .blue: .blue
        }
    }
}

struct CurveCanvas: View {
    enum Phase {
        case changed
        case ended(before: [CGPoint])
    }

    let points: [CGPoint]
    let color: Color
    let onChange: (Phase, [CGPoint]) -> Void

    @State private var dragStart: [CGPoint]?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Canvas { context, size in draw(in: &context, size: size) }
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    Circle()
                        .fill(Color.black)
                        .overlay(Circle().strokeBorder(color, lineWidth: 1.5))
                        .frame(width: 12, height: 12)
                        .contentShape(Circle().inset(by: -6))
                        .position(screen(point, in: geometry.size))
                        .gesture(drag(index: index, size: geometry.size))
                        .accessibilityLabel("Curve point \(index + 1)")
                }
            }
            .coordinateSpace(name: "curve")
        }
        .background(Color.black.opacity(0.35), in: .rect(cornerRadius: 8))
    }

    private func screen(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
    }

    private func drag(index: Int, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("curve"))
            .onChanged { value in
                let start = dragStart ?? points
                dragStart = start
                let target = CGPoint(x: value.location.x / size.width, y: 1 - value.location.y / size.height)
                onChange(.changed, CurveEditing.moving(points, index: index, to: target))
            }
            .onEnded { _ in
                if let start = dragStart { onChange(.ended(before: start), points) }
                dragStart = nil
            }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        var grid = Path()
        for fraction in [0.25, 0.5, 0.75] {
            grid.move(to: CGPoint(x: size.width * fraction, y: 0))
            grid.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
            grid.move(to: CGPoint(x: 0, y: size.height * fraction))
            grid.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
        }
        context.stroke(grid, with: .color(.white.opacity(0.08)), lineWidth: 1)
        var curve = Path()
        curve.addLines(points.map { screen($0, in: size) })
        context.stroke(curve, with: .color(color), lineWidth: 1.5)
    }
}
