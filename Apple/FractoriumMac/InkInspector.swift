import FractoriumCore
import SwiftUI

struct InkEditing {
    let document: FlameDocument
    let itemID: FlameItem.ID
    let undoManager: UndoManager?

    static let impact = RenderImpact.filterAndAccum

    private var current: Flame? { document.flame(for: itemID) }

    func live(_ change: (inout InkStyle) -> Void) {
        guard var flame = current else { return }
        flame.ink = Self.changed(flame.ink, change)
        document.setFlameLive(flame, for: itemID, impact: Self.impact)
    }

    func commit(_ actionName: String, restoring change: (inout InkStyle) -> Void) {
        guard var before = current else { return }
        before.ink = Self.changed(before.ink, change)
        document.commitFlame(from: before, for: itemID, actionName: actionName, impact: Self.impact, undoManager: undoManager)
    }

    func apply(_ actionName: String, _ change: (inout InkStyle) -> Void) {
        document.edit(itemID, actionName: actionName, impact: Self.impact, undoManager: undoManager) { flame in
            flame.ink = Self.changed(flame.ink, change)
        }
    }

    private static func changed(_ style: InkStyle, _ change: (inout InkStyle) -> Void) -> InkStyle {
        var copy = style
        change(&copy)
        return copy
    }
}

struct BackgroundSection: View {
    let style: InkStyle
    let editing: InkEditing

    var body: some View {
        InspectorSection(title: "Background", accessory: { modePicker }) {
            if style.enabled {
                PaperPicker(style: style, editing: editing)
                InkColorControls(style: style, editing: editing)
                InkToneControls(style: style, editing: editing)
            } else {
                Text("Light on a black background")
                    .font(.caption)
                    .foregroundStyle(DesignStyle.secondaryText)
            }
        }
    }

    private var modePicker: some View {
        Picker("Background mode", selection: Binding(get: { style.enabled }, set: { enabled in editing.apply(enabled ? "Ink Mode" : "Glow Mode") { $0.enabled = enabled } })) {
            Text("Glow").tag(false)
            Text("Ink").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 120)
        .accessibilityIdentifier("background-mode")
    }
}

struct PaperPicker: View {
    let style: InkStyle
    let editing: InkEditing

    var body: some View {
        HStack(spacing: 8) {
            Text("Paper").foregroundStyle(DesignStyle.secondaryText)
            Spacer()
            ForEach(InkPaper.all) { paper in
                Button { editing.apply("Paper") { $0.paper = paper.color } } label: {
                    Circle()
                        .fill(paper.color.swiftUIColor)
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(style.paper == paper.color ? Color.accentColor : Color.white.opacity(0.25), lineWidth: style.paper == paper.color ? 2 : 1))
                }
                .buttonStyle(.plain)
                .help(paper.name)
                .accessibilityLabel(paper.name)
            }
            AnchoredColorPicker(label: "Custom paper", color: Binding(get: { style.paper.swiftUIColor }, set: { color in editing.apply("Paper") { $0.paper = InkColor(color) } }))
        }
    }
}

struct InkColorControls: View {
    let style: InkStyle
    let editing: InkEditing

    var body: some View {
        HStack {
            Text("Inks").foregroundStyle(DesignStyle.secondaryText)
            Spacer()
            Picker("Inks", selection: Binding(get: { style.colorSource }, set: { source in editing.apply("Ink Colors") { $0.colorSource = source } })) {
                Text("Palette").tag(InkStyle.ColorSource.palette)
                Text("Glow hue").tag(InkStyle.ColorSource.glowHue)
            }
            .labelsHidden()
            .frame(width: 130)
            presetMenu
        }
    }

    private var presetMenu: some View {
        Menu {
            ForEach(InkPreset.allCases) { preset in
                Button(preset.title) { editing.apply("\(preset.title) Ink") { $0 = preset.applied(to: $0) } }
            }
        } label: {
            Image(systemName: "paintpalette")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Ink styles")
        .accessibilityLabel("Ink styles")
    }
}

struct InkToneControls: View {
    let style: InkStyle
    let editing: InkEditing

    var body: some View {
        Toggle("Auto exposure", isOn: Binding(get: { style.autoExposure }, set: { auto in editing.apply("Auto Exposure") { $0.autoExposure = auto } }))
            .toggleStyle(.switch)
            .controlSize(.small)
            .foregroundStyle(DesignStyle.secondaryText)
        ForEach(InkSlider.all) { slider in
            ParameterSlider(
                spec: slider.config,
                value: style[keyPath: slider.keyPath],
                onLiveChange: { value in editing.live { $0[keyPath: slider.keyPath] = value } },
                onCommit: { start, _ in editing.commit(slider.config.label) { $0[keyPath: slider.keyPath] = start } })
        }
    }
}

struct InkSlider: Identifiable {
    let config: SliderConfig
    let keyPath: WritableKeyPath<InkStyle, Double>

    var id: String { config.label }

    @MainActor static let all: [InkSlider] = [
        InkSlider(config: SliderConfig(label: "Exposure", range: -2...2, step: 0.05, fractionDigits: 2, defaultValue: 0), keyPath: \.exposure),
        InkSlider(config: SliderConfig(label: "Definition", range: 0...1.5, step: 0.01, fractionDigits: 2, defaultValue: 0.5), keyPath: \.definition),
        InkSlider(config: SliderConfig(label: "Faint areas", range: 0...1, step: 0.01, fractionDigits: 2, defaultValue: 0.1), keyPath: \.faint),
        InkSlider(config: SliderConfig(label: "Dense cores", range: 0...1, step: 0.01, fractionDigits: 2, defaultValue: 0.3), keyPath: \.cores),
        InkSlider(config: SliderConfig(label: "Paper threshold", range: 0...0.5, step: 0.005, fractionDigits: 3, defaultValue: 0.06), keyPath: \.paperThreshold),
        InkSlider(config: SliderConfig(label: "Smoothing", range: 0...1, step: 0.01, fractionDigits: 2, defaultValue: 0.5), keyPath: \.smoothing),
        InkSlider(config: SliderConfig(label: "Grain", range: 0...1, step: 0.01, fractionDigits: 2, defaultValue: 0), keyPath: \.grain)
    ]
}

extension InkColor {
    var swiftUIColor: Color { Color(red: red, green: green, blue: blue) }

    init(_ color: Color) {
        let resolved = NSColor(color).usingColorSpace(.sRGB) ?? .white
        self.init(red: Double(resolved.redComponent), green: Double(resolved.greenComponent), blue: Double(resolved.blueComponent))
    }
}
