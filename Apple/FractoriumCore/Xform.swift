import CxxStdlib
import EmberKit

public enum VariationKind: String, CaseIterable, Sendable {
    case pre
    case normal
    case post

    var native: ek.VariationKind {
        switch self {
        case .pre: .pre
        case .normal: .normal
        case .post: .post
        }
    }

    init(_ native: ek.VariationKind) {
        switch native {
        case .pre: self = .pre
        case .post: self = .post
        default: self = .normal
        }
    }
}

public enum XformField: CaseIterable, Sendable {
    case weight
    case colorIndex
    case colorSpeed
    case opacity
    case directColor

    var native: ek.XformField {
        switch self {
        case .weight: .weight
        case .colorIndex: .colorIndex
        case .colorSpeed: .colorSpeed
        case .opacity: .opacity
        case .directColor: .directColor
        }
    }
}

public enum AffineKind: Sendable {
    case pre
    case post

    var native: ek.AffineKind { self == .pre ? .pre : .post }
}

public struct Affine: Equatable, Sendable {
    public var a, b, c, d, e, f: Double

    public init(a: Double, b: Double, c: Double, d: Double, e: Double, f: Double) {
        (self.a, self.b, self.c, self.d, self.e, self.f) = (a, b, c, d, e, f)
    }

    public static let identity = Affine(a: 1, b: 0, c: 0, d: 0, e: 1, f: 0)

    init(_ native: ek.Affine) {
        self.init(a: native.a, b: native.b, c: native.c, d: native.d, e: native.e, f: native.f)
    }

    var native: ek.Affine {
        var affine = ek.Affine()
        (affine.a, affine.b, affine.c, affine.d, affine.e, affine.f) = (a, b, c, d, e, f)
        return affine
    }
}

public struct VariationParameter: Identifiable, Equatable, Sendable {
    public let name: String
    public let value: Double
    public let defaultValue: Double
    public let minimum: Double
    public let maximum: Double

    public var id: String { name }
}

public struct VariationInstance: Identifiable, Equatable, Sendable {
    public let name: String
    public let kind: VariationKind
    public let weight: Double
    public let parameters: [VariationParameter]

    public var id: String { "\(kind.rawValue)_\(name)" }
}

public struct Xform: Equatable, Sendable {
    public let isFinal: Bool
    public let weight: Double
    public let colorIndex: Double
    public let colorSpeed: Double
    public let opacity: Double
    public let directColor: Double
    public let preAffine: Affine
    public let postAffine: Affine
    public let variations: [VariationInstance]
    public let xaos: [Double]

    public func value(of field: XformField) -> Double {
        switch field {
        case .weight: weight
        case .colorIndex: colorIndex
        case .colorSpeed: colorSpeed
        case .opacity: opacity
        case .directColor: directColor
        }
    }

    public func affine(_ kind: AffineKind) -> Affine {
        kind == .pre ? preAffine : postAffine
    }

    init(_ native: ek.XformInfo) {
        isFinal = native.isFinal
        weight = native.weight
        colorIndex = native.colorIndex
        colorSpeed = native.colorSpeed
        opacity = native.opacity
        directColor = native.directColor
        preAffine = Affine(native.pre)
        postAffine = Affine(native.post)
        variations = native.variations.map(VariationInstance.init)
        xaos = native.xaos.map { $0 }
    }
}

extension VariationInstance {
    init(_ native: ek.VariationInfo) {
        name = String(native.name)
        kind = VariationKind(native.kind)
        weight = native.weight
        parameters = native.params.map {
            VariationParameter(name: String($0.name), value: $0.value, defaultValue: $0.defaultValue, minimum: $0.minimum, maximum: $0.maximum)
        }
    }
}

public struct CatalogVariation: Identifiable, Equatable, Sendable {
    public let name: String
    public let parameterCount: Int

    public var id: String { name }
}

public enum VariationCatalog {
    public static func all() -> [CatalogVariation] {
        ek.variationCatalog().map { CatalogVariation(name: String($0.name), parameterCount: Int($0.paramCount)) }
    }
}
