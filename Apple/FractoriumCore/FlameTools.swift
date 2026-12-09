import EmberKit

public enum MutationMode: CaseIterable, Sendable {
    case allVariations, oneTransform, addSymmetry, postTransforms, colorPalette, deleteTransform, allCoefficients

    public var label: String {
        switch self {
        case .allVariations: "Variations"
        case .oneTransform: "One Transform"
        case .addSymmetry: "Symmetry"
        case .postTransforms: "Post Transforms"
        case .colorPalette: "Colors"
        case .deleteTransform: "Remove a Transform"
        case .allCoefficients: "All Coefficients"
        }
    }

    var native: ek.MutationMode {
        switch self {
        case .allVariations: .allVariations
        case .oneTransform: .oneXformCoefs
        case .addSymmetry: .addSymmetry
        case .postTransforms: .postXforms
        case .colorPalette: .colorPalette
        case .deleteTransform: .deleteXform
        case .allCoefficients: .allCoefs
        }
    }
}

public enum CrossMode: CaseIterable, Sendable {
    case union, interpolate, alternate

    public var label: String {
        switch self {
        case .union: "Union"
        case .interpolate: "Interpolate"
        case .alternate: "Alternate"
        }
    }

    var native: ek.CrossMode {
        switch self {
        case .union: .unionOfTransforms
        case .interpolate: .interpolate
        case .alternate: .alternate
        }
    }
}

public enum SymmetryKind: CaseIterable, Sendable {
    case reflective, rotational, both

    public var label: String {
        switch self {
        case .reflective: "Reflective Symmetry"
        case .rotational: "Rotational Symmetry"
        case .both: "Reflective and Rotational Symmetry"
        }
    }

    var engineValue: Int32 {
        switch self {
        case .reflective: -1
        case .rotational: 2
        case .both: -2
        }
    }
}

public enum FlameTools {
    public static func random(width: Int = 1280, height: Int = 720) -> Flame {
        Flame(native: ek.randomFlame(Int32(width), Int32(height)))
    }

    public static func mutated(_ flame: Flame, mode: MutationMode) -> Flame {
        Flame(native: ek.mutatedFlame(flame.native, mode.native))
    }

    public static func crossed(_ first: Flame, _ second: Flame, mode: CrossMode) -> Flame {
        Flame(native: ek.crossedFlame(first.native, second.native, mode.native))
    }

    public static func rotationSequence(_ flame: Flame, frames: Int, clockwise: Bool = true) -> [Flame] {
        ek.rotationSequence(flame.native, Int32(frames), clockwise).map { Flame(native: $0) }
    }
}

extension Flame {
    @discardableResult
    public mutating func flatten() -> Bool { native.flatten() }

    @discardableResult
    public mutating func unflatten() -> Bool { native.unflatten() }

    public mutating func addSymmetry(_ kind: SymmetryKind) {
        native.addSymmetry(kind.engineValue)
    }
}
