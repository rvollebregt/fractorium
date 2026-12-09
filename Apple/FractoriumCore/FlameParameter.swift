import EmberKit

public enum FlameParameter: CaseIterable, Sendable {
    case brightness
    case gamma
    case gammaThreshold
    case vibrancy
    case highlightPower
    case centerX
    case centerY
    case scale
    case zoom
    case rotate
    case quality
    case supersample
    case spatialFilterRadius
    case deMinRadius
    case deMaxRadius
    case deCurve

    var native: ek.FlameParameter {
        switch self {
        case .brightness: .brightness
        case .gamma: .gamma
        case .gammaThreshold: .gammaThreshold
        case .vibrancy: .vibrancy
        case .highlightPower: .highlightPower
        case .centerX: .centerX
        case .centerY: .centerY
        case .scale: .scale
        case .zoom: .zoom
        case .rotate: .rotate
        case .quality: .quality
        case .supersample: .supersample
        case .spatialFilterRadius: .spatialFilterRadius
        case .deMinRadius: .deMinRadius
        case .deMaxRadius: .deMaxRadius
        case .deCurve: .deCurve
        }
    }
}
