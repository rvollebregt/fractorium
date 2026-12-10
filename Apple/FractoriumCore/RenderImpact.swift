import EmberKit

public enum RenderImpact: Int, Comparable, Sendable {
    case accumOnly = 1
    case filterAndAccum = 2
    case keepIterating = 3
    case fullRender = 4

    public static func < (lhs: RenderImpact, rhs: RenderImpact) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var native: ek.RenderImpact {
        switch self {
        case .accumOnly: .accumOnly
        case .filterAndAccum: .filterAndAccum
        case .keepIterating: .keepIterating
        case .fullRender: .fullRender
        }
    }
}
