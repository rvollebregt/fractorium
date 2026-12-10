import AppKit
import FractoriumCore
import SwiftUI

struct GradientEditorSheet: View {
    let original: PaletteState
    let onLive: (PaletteState) -> Void
    let onFinish: (_ apply: Bool) -> Void

    @State private var stops: GradientStops
    @State private var selection: UUID?

    init(original: PaletteState, onLive: @escaping (PaletteState) -> Void, onFinish: @escaping (Bool) -> Void) {
        self.original = original
        self.onLive = onLive
        self.onFinish = onFinish
        _stops = State(initialValue: GradientStops(palette: original.applied))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Edit Gradient").font(.title3.weight(.semibold))
            GradientStopBar(stops: $stops, selection: $selection, onChange: push)
            selectedStopControls
            toolRow
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onFinish(false) }
                    .keyboardShortcut(.cancelAction)
                Button("Apply") { onFinish(true) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    @ViewBuilder private var selectedStopControls: some View {
        if let id = selection, let stop = stops.stops.first(where: { $0.id == id }) {
            HStack(spacing: 12) {
                Text("Color").foregroundStyle(.secondary)
                AnchoredColorPicker(label: "Stop color", color: colorBinding(for: id))
                Text("Position").foregroundStyle(.secondary)
                NumberField(label: "Position", value: stop.position, fractionDigits: 3, width: 70) { value in
                    stops.moveStop(id, to: value)
                    push()
                }
                Spacer()
                Button("Remove Stop") {
                    if stops.removeStop(id) { selection = nil }
                    push()
                }
                .disabled(stops.stops.count <= 2)
            }
        } else {
            Text("Click the gradient to add a stop, or select a marker to edit it.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var toolRow: some View {
        HStack {
            Button("Distribute Evenly") { stops.distributeEvenly(); push() }
            Button("Reverse") { stops.reverse(); push() }
            Button("Random Colors") {
                var generator = SystemRandomNumberGenerator()
                stops.randomizeColors(using: &generator)
                push()
            }
            Spacer()
            Text("\(stops.stops.count) stops").foregroundStyle(.secondary)
        }
    }

    private func colorBinding(for id: UUID) -> Binding<Color> {
        Binding(
            get: { Color(paletteColor: stops.stops.first { $0.id == id }?.color ?? SIMD4(0, 0, 0, 1)) },
            set: { color in
                stops.setColor(color.paletteColor, of: id)
                push()
            }
        )
    }

    private func push() {
        onLive(PaletteState(base: stops.palette(named: original.base.name)))
    }
}

struct GradientStopBar: View {
    @Binding var stops: GradientStops
    @Binding var selection: UUID?
    let onChange: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                PaletteGradient(palette: stops.palette(named: ""), height: 48, cornerRadius: 8)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        selection = stops.addStop(at: location.x / geometry.size.width)
                        onChange()
                    }
                ForEach(stops.stops) { stop in
                    marker(stop, width: geometry.size.width)
                }
            }
            .coordinateSpace(name: "stops")
        }
        .frame(height: 70)
    }

    private func marker(_ stop: GradientStop, width: CGFloat) -> some View {
        let isSelected = stop.id == selection
        return Triangle()
            .fill(Color(paletteColor: stop.color))
            .overlay(Triangle().stroke(isSelected ? Color.accentColor : Color.white, lineWidth: isSelected ? 2 : 1))
            .frame(width: 14, height: 14)
            .position(x: stop.position * width, y: 58)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("stops"))
                    .onChanged { value in
                        selection = stop.id
                        stops.moveStop(stop.id, to: value.location.x / width)
                        onChange()
                    }
            )
            .accessibilityLabel("Gradient stop at \(Int(stop.position * 100)) percent")
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

extension Color {
    var paletteColor: SIMD4<Float> {
        let resolved = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return SIMD4(Float(resolved.redComponent), Float(resolved.greenComponent), Float(resolved.blueComponent), 1)
    }
}
