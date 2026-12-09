import CoreGraphics
import EmberKit

public enum CurveChannel: Int, CaseIterable, Sendable {
    case overall = 0
    case red = 1
    case green = 2
    case blue = 3

    public var label: String {
        switch self {
        case .overall: "All"
        case .red: "Red"
        case .green: "Green"
        case .blue: "Blue"
        }
    }
}

public enum CurveEditing {
    public static let minimumSpacing = 0.01

    public static func moving(_ points: [CGPoint], index: Int, to target: CGPoint) -> [CGPoint] {
        guard points.indices.contains(index) else { return points }
        var result = points
        let y = min(max(target.y, 0), 1)
        let x: CGFloat
        if index == 0 || index == points.count - 1 {
            x = points[index].x
        } else {
            let lower = points[index - 1].x + minimumSpacing
            let upper = points[index + 1].x - minimumSpacing
            x = min(max(target.x, lower), upper)
        }
        result[index] = CGPoint(x: x, y: y)
        return result
    }

    public static func isDefault(_ points: [CGPoint]) -> Bool {
        points.allSatisfy { abs($0.x - $0.y) < 1e-6 }
    }
}

extension Flame {
    public func curvePoints(_ channel: CurveChannel) -> [CGPoint] {
        let values = native.curvePoints(Int32(channel.rawValue)).map { $0 }
        return stride(from: 0, to: values.count - 1, by: 2).map { CGPoint(x: values[$0], y: values[$0 + 1]) }
    }

    @discardableResult
    public mutating func setCurvePoints(_ points: [CGPoint], channel: CurveChannel) -> Bool {
        var list = ek.CurvePoints()
        points.forEach { list.push_back(Double($0.x)); list.push_back(Double($0.y)) }
        return native.setCurvePoints(Int32(channel.rawValue), list)
    }

    public mutating func resetCurves(_ channel: CurveChannel? = nil) {
        native.resetCurves(Int32(channel?.rawValue ?? -1))
    }
}
