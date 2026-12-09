import Foundation

public enum AffineOperation: Sendable, Equatable {
    case rotate(degrees: Double)
    case scale(Double)
    case flipHorizontal
    case flipVertical
    case reset

    public func applied(to affine: Affine) -> Affine {
        switch self {
        case .rotate(let degrees): Self.rotated(affine, degrees: degrees)
        case .scale(let factor): Self.scaled(affine, factor: factor)
        case .flipHorizontal: Affine(a: -affine.a, b: -affine.b, c: affine.c, d: affine.d, e: affine.e, f: affine.f)
        case .flipVertical: Affine(a: affine.a, b: affine.b, c: affine.c, d: -affine.d, e: -affine.e, f: affine.f)
        case .reset: .identity
        }
    }

    private static func rotated(_ affine: Affine, degrees: Double) -> Affine {
        let radians = degrees * .pi / 180
        let (cosine, sine) = (cos(radians), sin(radians))
        return Affine(
            a: affine.a * cosine - affine.d * sine, b: affine.b * cosine - affine.e * sine, c: affine.c,
            d: affine.a * sine + affine.d * cosine, e: affine.b * sine + affine.e * cosine, f: affine.f)
    }

    private static func scaled(_ affine: Affine, factor: Double) -> Affine {
        Affine(a: affine.a * factor, b: affine.b * factor, c: affine.c, d: affine.d * factor, e: affine.e * factor, f: affine.f)
    }
}
