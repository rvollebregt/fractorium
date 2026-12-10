import CxxStdlib
import EmberKit

extension Flame {
    public var xforms: [Xform] {
        native.xforms().map(Xform.init)
    }

    @discardableResult
    public mutating func set(_ field: XformField, to value: Double, xform index: Int) -> Bool {
        native.setXformField(Int32(index), field.native, value)
    }

    @discardableResult
    public mutating func setAffine(_ affine: Affine, kind: AffineKind, xform index: Int) -> Bool {
        native.setAffine(Int32(index), kind.native, affine.native)
    }

    @discardableResult
    public mutating func addVariation(_ name: String, kind: VariationKind, weight: Double = 1, xform index: Int) -> Bool {
        native.addVariation(Int32(index), std.string(name), kind.native, weight)
    }

    @discardableResult
    public mutating func removeVariation(_ name: String, kind: VariationKind, xform index: Int) -> Bool {
        native.removeVariation(Int32(index), std.string(name), kind.native)
    }

    @discardableResult
    public mutating func setVariationWeight(_ weight: Double, name: String, kind: VariationKind, xform index: Int) -> Bool {
        native.setVariationWeight(Int32(index), std.string(name), kind.native, weight)
    }

    @discardableResult
    public mutating func setVariationParameter(_ parameter: String, to value: Double, name: String, kind: VariationKind, xform index: Int) -> Bool {
        native.setVariationParam(Int32(index), std.string(name), kind.native, std.string(parameter), value)
    }

    @discardableResult
    public mutating func setXaos(from: Int, to: Int, value: Double) -> Bool {
        native.setXaos(Int32(from), Int32(to), value)
    }

    @discardableResult
    public mutating func addXform() -> Int {
        Int(native.addXform())
    }

    @discardableResult
    public mutating func duplicateXform(_ index: Int) -> Int? {
        let result = Int(native.duplicateXform(Int32(index)))
        return result >= 0 ? result : nil
    }

    @discardableResult
    public mutating func deleteXform(_ index: Int) -> Bool {
        native.deleteXform(Int32(index))
    }

    @discardableResult
    public mutating func addFinalXform() -> Bool {
        native.addFinalXform()
    }

    @discardableResult
    public mutating func appendXform(from source: Flame, index: Int) -> Int? {
        let result = Int(native.appendXformFrom(source.native, Int32(index)))
        return result >= 0 ? result : nil
    }
}
