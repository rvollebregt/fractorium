import CxxStdlib
import EmberKit

public struct Flame: @unchecked Sendable {
    var native: ek.Flame

    init(native: ek.Flame) {
        self.native = native
    }

    public var name: String {
        get { String(native.name()) }
        set { native.setName(std.string(newValue)) }
    }

    public var width: Int { Int(native.width()) }
    public var height: Int { Int(native.height()) }
    public var xformCount: Int { Int(native.xformCount()) }
    public var hasFinalXform: Bool { native.hasFinalXform() }
    public var xml: String { String(native.xml()) }

    public mutating func setSize(width: Int, height: Int) {
        native.setSize(Int32(width), Int32(height))
    }

    public func fitted(within maxDimension: Int) -> Flame {
        let longest = max(width, height)
        guard longest > maxDimension, longest > 0 else { return self }
        let factor = Double(maxDimension) / Double(longest)
        var copy = self
        copy.setSize(width: max(1, Int((Double(width) * factor).rounded())), height: max(1, Int((Double(height) * factor).rounded())))
        return copy
    }

    public subscript(parameter: FlameParameter) -> Double {
        get { native.parameter(parameter.native) }
        set { native.setParameter(parameter.native, newValue) }
    }
}

extension Flame {
    public var displayName: String {
        name.replacingOccurrences(of: "_", with: " ")
    }

    public var structureSummary: String {
        let transforms = xformCount == 1 ? "1 transform" : "\(xformCount) transforms"
        return hasFinalXform ? transforms + " + final" : transforms
    }
}
