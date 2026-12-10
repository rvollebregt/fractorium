public struct InkPaper: Identifiable, Sendable {
    public let name: String
    public let color: InkColor

    public var id: String { name }

    public static let all: [InkPaper] = [
        InkPaper(name: "Warm white", color: InkColor(hex: "#FAF6EE")),
        InkPaper(name: "Pure white", color: InkColor(hex: "#FFFFFF")),
        InkPaper(name: "Cool white", color: InkColor(hex: "#F2F5F7")),
        InkPaper(name: "Cream", color: InkColor(hex: "#F3EAD6")),
        InkPaper(name: "Newsprint", color: InkColor(hex: "#E8E4DA"))
    ]
}

public enum InkPreset: String, CaseIterable, Identifiable, Sendable {
    case standard
    case watercolor
    case etching
    case sumi
    case riso

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .standard: "Standard"
        case .watercolor: "Watercolor"
        case .etching: "Etching"
        case .sumi: "Sumi"
        case .riso: "Riso"
        }
    }

    public func applied(to style: InkStyle) -> InkStyle {
        var result = style
        result.enabled = true
        let values = tone
        result.definition = values.definition
        result.faint = values.faint
        result.cores = values.cores
        result.paperThreshold = values.threshold
        result.smoothing = values.smoothing
        result.grain = values.grain
        return result
    }

    private var tone: (definition: Double, faint: Double, cores: Double, threshold: Double, smoothing: Double, grain: Double) {
        switch self {
        case .standard: (0.5, 0.1, 0.3, 0.06, 0.5, 0)
        case .watercolor: (0.2, 0.45, 0.05, 0.04, 0.8, 0.05)
        case .etching: (0.9, 0.05, 0.6, 0.08, 0.3, 0)
        case .sumi: (0.6, 0.2, 0.5, 0.06, 0.6, 0)
        case .riso: (0.45, 0.15, 0.2, 0.06, 0.5, 0.35)
        }
    }
}
