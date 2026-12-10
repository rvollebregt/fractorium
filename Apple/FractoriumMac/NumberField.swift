import SwiftUI

struct NumberField: View {
    let label: String
    let value: Double
    var fractionDigits = 3
    var width: CGFloat? = nil
    var commitsWhileTyping = false
    let onCommit: (Double) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(label, text: $text)
            .labelsHidden()
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .focused($focused)
            .onSubmit(commit)
            .onChange(of: focused) { if !focused { commit() } }
            .onChange(of: text) { commitWhileTyping() }
            .frame(width: width)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .valuePill()
            .accessibilityLabel(label)
            .accessibilityIdentifier(label)
            .onAppear { text = formatted(value) }
            .onChange(of: value) { if let refreshed = NumberText.refreshed(text, for: value, format: formatted) { text = refreshed } }
    }

    private func formatted(_ number: Double) -> String {
        NumberText.formatted(number, fractionDigits: fractionDigits)
    }

    private func commitWhileTyping() {
        guard commitsWhileTyping, let parsed = NumberText.parsed(text), parsed != value else { return }
        onCommit(parsed)
    }

    private func commit() {
        guard let parsed = NumberText.parsed(text) else {
            text = formatted(value)
            return
        }
        if parsed != value { onCommit(parsed) }
        text = formatted(parsed)
    }
}
