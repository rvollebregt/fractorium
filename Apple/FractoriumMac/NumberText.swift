import Foundation

enum NumberText {
    static func formatted(_ number: Double, fractionDigits: Int) -> String {
        number.formatted(.number.precision(.fractionLength(0...fractionDigits)))
    }

    static func parsed(_ text: String) -> Double? {
        try? Double(text, format: .number)
    }

    static func refreshed(_ text: String, for value: Double, format: (Double) -> String) -> String? {
        if let current = parsed(text), current == value || format(current) == format(value) { return nil }
        return format(value)
    }
}
