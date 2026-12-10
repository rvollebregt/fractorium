public struct SliderConfig: Sendable {
    public let label: String
    public let range: ClosedRange<Double>
    public let step: Double
    public let fractionDigits: Int
    public let defaultValue: Double?

    public init(label: String, range: ClosedRange<Double>, step: Double, fractionDigits: Int, defaultValue: Double? = nil) {
        self.label = label
        self.range = range
        self.step = step
        self.fractionDigits = fractionDigits
        self.defaultValue = defaultValue
    }

    public func formatted(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)))
    }

    public func snapped(_ value: Double) -> Double {
        (value / step).rounded() * step
    }

    public func clampedToRange(_ value: Double) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

extension ParameterSpec {
    public var slider: SliderConfig {
        SliderConfig(label: label, range: range, step: step, fractionDigits: fractionDigits, defaultValue: defaultValue)
    }
}

extension XformField {
    public var slider: SliderConfig {
        switch self {
        case .weight: SliderConfig(label: "Weight", range: 0...5, step: 0.01, fractionDigits: 2)
        case .colorIndex: SliderConfig(label: "Color index", range: 0...1, step: 0.001, fractionDigits: 3)
        case .colorSpeed: SliderConfig(label: "Color speed", range: -1...1, step: 0.01, fractionDigits: 2, defaultValue: 0.5)
        case .opacity: SliderConfig(label: "Opacity", range: 0...1, step: 0.01, fractionDigits: 2, defaultValue: 1)
        case .directColor: SliderConfig(label: "Direct color", range: 0...2, step: 0.01, fractionDigits: 2, defaultValue: 1)
        }
    }
}
