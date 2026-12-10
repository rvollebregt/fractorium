import FractoriumCore
import SwiftUI

struct ParameterSlider: View {
    let spec: SliderConfig
    let value: Double
    let onLiveChange: (Double) -> Void
    let onCommit: (_ from: Double, _ to: Double) -> Void

    @State private var drag = SliderDrag()
    @State private var text = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(spec.label)
                    .foregroundStyle(DesignStyle.secondaryText)
                    .lineLimit(1)
                    .frame(width: 118, alignment: .leading)
                ResettableSlider(
                    value: spec.clampedToRange(value), range: spec.range, label: spec.label,
                    onChange: changed, onEditingChanged: editingChanged, onDoubleClick: resetToDefault)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture(count: 2).onEnded(resetToDefault))
            .help(resetHelp)
            valueField
        }
        .frame(minHeight: 28)
        .onAppear { text = spec.formatted(value) }
        .onChange(of: value) { if let refreshed = NumberText.refreshed(text, for: value, format: spec.formatted) { text = refreshed } }
    }

    private var valueField: some View {
        TextField(spec.label, text: $text)
            .labelsHidden()
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .focused($fieldFocused)
            .onSubmit(commitText)
            .frame(width: 62)
            .valuePill()
            .accessibilityIdentifier("value-\(spec.label)")
    }

    private func changed(_ newValue: Double) {
        let snapped = spec.snapped(newValue)
        drag.update(to: snapped)
        onLiveChange(snapped)
    }

    private func editingChanged(_ editing: Bool) {
        if editing {
            drag.begin(at: value)
        } else if let change = drag.end() {
            onCommit(change.from, change.to)
        }
    }

    private var resetHelp: String {
        spec.defaultValue.map { "Double-click to reset to \(spec.formatted($0))" } ?? ""
    }

    private func resetToDefault() {
        guard let defaultValue = spec.defaultValue, defaultValue != value else { return }
        SliderCommit.apply(from: value, to: defaultValue, live: onLiveChange, commit: onCommit)
    }

    private func commitText() {
        guard let parsed = try? Double(text, format: .number) else {
            text = spec.formatted(value)
            return
        }
        SliderCommit.apply(from: value, to: parsed, live: onLiveChange, commit: onCommit)
        text = spec.formatted(parsed)
    }
}

enum SliderCommit {
    static func apply(from start: Double, to end: Double, live: (Double) -> Void, commit: (_ from: Double, _ to: Double) -> Void) {
        live(end)
        commit(start, end)
    }
}
