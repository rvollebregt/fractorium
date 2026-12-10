import FractoriumCore
import SwiftUI

struct PaletteGradient: View {
    let palette: Palette
    var height: CGFloat = 22
    var cornerRadius: CGFloat = 5

    var body: some View {
        LinearGradient(colors: palette.samples(32).map(Color.init(paletteColor:)), startPoint: .leading, endPoint: .trailing)
            .frame(height: height)
            .clipShape(.rect(cornerRadius: cornerRadius))
            .accessibilityHidden(true)
    }
}

extension Color {
    init(paletteColor color: SIMD4<Float>) {
        self.init(.sRGB, red: Double(color.x), green: Double(color.y), blue: Double(color.z), opacity: 1)
    }
}

struct GradientSession: Identifiable {
    let id = UUID()
    let original: PaletteState
}

struct CurveEditingCallbacks {
    let live: (Flame) -> Void
    let commit: (_ before: Flame, _ actionName: String) -> Void
    let replace: (_ flame: Flame, _ actionName: String) -> Void
}

struct PaletteInspector: View {
    let state: PaletteState
    let flame: Flame
    let curves: CurveEditingCallbacks
    let onLive: (PaletteState) -> Void
    let onCommit: (_ before: PaletteState, _ actionName: String) -> Void
    let onReplace: (_ state: PaletteState, _ actionName: String) -> Void

    @State private var editingGradient: GradientSession?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            currentSection
            adjustSection
            CurvesEditor(flame: flame, onLive: curves.live, onCommit: curves.commit, onReplace: curves.replace)
            PaletteBrowser(selectedName: state.base.name) { palette in
                onReplace(state.choosing(palette), "Choose Palette")
            }
        }
        .sheet(item: $editingGradient) { session in
            GradientEditorSheet(original: session.original, onLive: onLive) { apply in
                if apply { onCommit(session.original, "Edit Gradient") } else { onLive(session.original) }
                editingGradient = nil
            }
        }
    }

    private var currentSection: some View {
        InspectorSection(title: state.base.name.isEmpty ? "Palette" : state.base.name) {
            Text(state.base.name).font(.caption).hidden().accessibilityIdentifier("currentPalette").accessibilityValue(state.base.name)
            PaletteGradient(palette: state.applied, height: 44, cornerRadius: 9)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.12)))
            HStack {
                Text("\(state.applied.colors.count) colors")
                    .font(.caption)
                    .foregroundStyle(DesignStyle.secondaryText)
                Spacer()
                Button("Edit Gradient…") { editingGradient = GradientSession(original: state) }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
    }

    private var adjustSection: some View {
        InspectorSection(title: "Adjust", accessory: { HStack(spacing: 6) { randomAdjustButton; resetButton } }) {
            ForEach(PaletteAdjustmentField.allCases, id: \.self) { field in
                ParameterSlider(
                    spec: field.slider,
                    value: state.adjustment[keyPath: field.keyPath],
                    onLiveChange: { onLive(state.setting(field, to: $0)) },
                    onCommit: { from, to in
                        onLive(state.setting(field, to: to))
                        if from != to { onCommit(state.setting(field, to: from), field.slider.label) }
                    }
                )
            }
        }
    }

    private var randomAdjustButton: some View {
        Button {
            var generator = SystemRandomNumberGenerator()
            var randomized = state
            randomized.adjustment = .random(using: &generator)
            onReplace(randomized, "Random Adjustment")
        } label: {
            Image(systemName: "dice")
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        .help("Random adjustment")
        .accessibilityLabel("Random adjustment")
    }

    @ViewBuilder private var resetButton: some View {
        if !state.adjustment.isNone {
            Button("Reset") { onReplace(PaletteState(base: state.base), "Reset Palette Adjustments") }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
    }
}

struct PaletteBrowser: View {
    let selectedName: String
    let onChoose: (Palette) -> Void

    @State private var collection: PaletteCollection?
    @State private var palettes: [Palette] = []
    @State private var search = ""

    var body: some View {
        InspectorSection(title: "Palettes", accessory: { HStack(spacing: 6) { randomPaletteButton; collectionPicker } }) {
            SearchField(text: $search, prompt: "Search palettes")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Array(filtered.enumerated()), id: \.offset) { _, palette in
                    swatch(palette)
                }
            }
        }
        .onAppear(perform: selectDefaultCollection)
        .onChange(of: collection) { palettes = collection.map(PaletteLibrary.palettes(in:)) ?? [] }
    }

    private var collectionPicker: some View {
        Picker("Collection", selection: $collection) {
            ForEach(PaletteLibrary.collections()) { Text($0.name).tag(Optional($0)) }
        }
        .labelsHidden()
        .frame(maxWidth: 170)
    }

    private var randomPaletteButton: some View {
        Button {
            if let palette = palettes.randomElement() { onChoose(palette) }
        } label: {
            Image(systemName: "dice")
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        .disabled(palettes.isEmpty)
        .help("Random palette from this collection")
        .accessibilityLabel("Random palette")
    }

    private var filtered: [Palette] {
        guard !search.isEmpty else { return palettes }
        return palettes.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    private func swatch(_ palette: Palette) -> some View {
        let isSelected = palette.name == selectedName
        return Button { onChoose(palette) } label: {
            VStack(alignment: .leading, spacing: 4) {
                PaletteGradient(palette: palette)
                Text(palette.name).font(.caption).lineLimit(1)
            }
            .padding(5)
            .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(isSelected ? Color.accentColor : Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.name)
        .accessibilityIdentifier("swatch-\(palette.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectDefaultCollection() {
        guard collection == nil else { return }
        let all = PaletteLibrary.collections()
        collection = all.first { $0.name == "flam3-palettes.xml" } ?? all.first
    }
}
