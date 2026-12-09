public struct ParameterSpec: Identifiable, Sendable {
    public let label: String
    public let parameter: FlameParameter
    public let range: ClosedRange<Double>
    public let step: Double
    public let fractionDigits: Int
    public var defaultValue: Double? = nil

    public var id: FlameParameter { parameter }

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

public struct ParameterGroup: Identifiable, Sendable {
    public let title: String
    public let specs: [ParameterSpec]

    public var id: String { title }
}

extension ParameterGroup {
    public static let glowOnlyTitle = "Color"

    public static func flameGroups(inkMode: Bool) -> [ParameterGroup] {
        inkMode ? flameGroups.filter { $0.title != glowOnlyTitle } : flameGroups
    }

    public static func spec(for parameter: FlameParameter) -> ParameterSpec? {
        flameGroups.lazy.flatMap(\.specs).first { $0.parameter == parameter }
    }

    public static let flameGroups: [ParameterGroup] = [
        ParameterGroup(title: "Color", specs: [
            ParameterSpec(label: "Brightness", parameter: .brightness, range: 0...20, step: 0.1, fractionDigits: 1, defaultValue: 4),
            ParameterSpec(label: "Gamma", parameter: .gamma, range: 1...5, step: 0.01, fractionDigits: 2, defaultValue: 4),
            ParameterSpec(label: "Gamma threshold", parameter: .gammaThreshold, range: 0...1, step: 0.01, fractionDigits: 2, defaultValue: 0.1),
            ParameterSpec(label: "Vibrancy", parameter: .vibrancy, range: 0...2, step: 0.01, fractionDigits: 2, defaultValue: 1),
            ParameterSpec(label: "Highlight power", parameter: .highlightPower, range: -1...2, step: 0.01, fractionDigits: 2, defaultValue: 1)
        ]),
        ParameterGroup(title: "Camera", specs: [
            ParameterSpec(label: "Center X", parameter: .centerX, range: -2...2, step: 0.0001, fractionDigits: 4, defaultValue: 0),
            ParameterSpec(label: "Center Y", parameter: .centerY, range: -2...2, step: 0.0001, fractionDigits: 4, defaultValue: 0),
            ParameterSpec(label: "Scale", parameter: .scale, range: 1...10000, step: 1, fractionDigits: 0, defaultValue: 240),
            ParameterSpec(label: "Zoom", parameter: .zoom, range: 0...5, step: 0.01, fractionDigits: 2, defaultValue: 0),
            ParameterSpec(label: "Rotate", parameter: .rotate, range: -360...360, step: 0.01, fractionDigits: 2, defaultValue: 0)
        ]),
        ParameterGroup(title: "Quality & filtering", specs: [
            ParameterSpec(label: "Quality", parameter: .quality, range: 10...5000, step: 10, fractionDigits: 0, defaultValue: 1000),
            ParameterSpec(label: "Supersample", parameter: .supersample, range: 1...4, step: 1, fractionDigits: 0, defaultValue: 2),
            ParameterSpec(label: "Spatial filter", parameter: .spatialFilterRadius, range: 0.1...3, step: 0.01, fractionDigits: 2, defaultValue: 1),
            ParameterSpec(label: "DE min radius", parameter: .deMinRadius, range: 0...20, step: 0.1, fractionDigits: 1, defaultValue: 0),
            ParameterSpec(label: "DE max radius", parameter: .deMaxRadius, range: 0...20, step: 0.1, fractionDigits: 1, defaultValue: 9),
            ParameterSpec(label: "DE curve", parameter: .deCurve, range: 0...5, step: 0.01, fractionDigits: 2, defaultValue: 0.4)
        ])
    ]
}
