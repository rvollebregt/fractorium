import CoreGraphics
import Foundation

public struct CanvasMapping: Sendable {
    public let canvasCenter: CGPoint
    public let worldCenter: CGPoint
    public let pixelsPerUnit: Double
    public let rotateDegrees: Double

    public init(canvasCenter: CGPoint, worldCenter: CGPoint, pixelsPerUnit: Double, rotateDegrees: Double) {
        self.canvasCenter = canvasCenter
        self.worldCenter = worldCenter
        self.pixelsPerUnit = pixelsPerUnit
        self.rotateDegrees = rotateDegrees
    }

    public static let affineSpaceUnitsAcross = 4.0

    public static func affineSpace(canvasSize: CGSize) -> CanvasMapping {
        CanvasMapping(
            canvasCenter: CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2),
            worldCenter: .zero,
            pixelsPerUnit: Double(min(canvasSize.width, canvasSize.height)) / affineSpaceUnitsAcross,
            rotateDegrees: 0)
    }

    public init(flame: Flame, canvasSize: CGSize, displayScale: Double) {
        self.init(
            canvasCenter: CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2),
            worldCenter: CGPoint(x: flame[.centerX], y: flame[.centerY]),
            pixelsPerUnit: flame[.scale] * pow(2, flame[.zoom]) * displayScale,
            rotateDegrees: flame[.rotate])
    }

    public func screenPoint(forWorld point: CGPoint) -> CGPoint {
        let x = (Double(point.x) - Double(worldCenter.x)) * pixelsPerUnit
        let y = (Double(point.y) - Double(worldCenter.y)) * pixelsPerUnit
        let (cosine, sine) = trig
        return CGPoint(x: Double(canvasCenter.x) + x * cosine - y * sine, y: Double(canvasCenter.y) + x * sine + y * cosine)
    }

    public func worldPoint(forScreen point: CGPoint) -> CGPoint {
        guard pixelsPerUnit > 0 else { return worldCenter }
        let x = Double(point.x - canvasCenter.x)
        let y = Double(point.y - canvasCenter.y)
        let (cosine, sine) = trig
        let unrotatedX = x * cosine + y * sine
        let unrotatedY = -x * sine + y * cosine
        return CGPoint(x: Double(worldCenter.x) + unrotatedX / pixelsPerUnit, y: Double(worldCenter.y) + unrotatedY / pixelsPerUnit)
    }

    private var trig: (Double, Double) {
        let radians = rotateDegrees * .pi / 180
        return (cos(radians), sin(radians))
    }
}

public struct AffineTriangle: Equatable, Sendable {
    public var origin: CGPoint
    public var xAxis: CGPoint
    public var yAxis: CGPoint

    public init(origin: CGPoint, xAxis: CGPoint, yAxis: CGPoint) {
        self.origin = origin
        self.xAxis = xAxis
        self.yAxis = yAxis
    }

    public init(_ affine: Affine) {
        origin = CGPoint(x: affine.c, y: affine.f)
        xAxis = CGPoint(x: affine.c + affine.a, y: affine.f + affine.d)
        yAxis = CGPoint(x: affine.c + affine.b, y: affine.f + affine.e)
    }

    public var affine: Affine {
        Affine(
            a: Double(xAxis.x - origin.x), b: Double(yAxis.x - origin.x), c: Double(origin.x),
            d: Double(xAxis.y - origin.y), e: Double(yAxis.y - origin.y), f: Double(origin.y))
    }

    public func moving(_ vertex: Vertex, to point: CGPoint) -> AffineTriangle {
        var result = self
        switch vertex {
        case .origin:
            let dx = point.x - origin.x, dy = point.y - origin.y
            result.origin = point
            result.xAxis = CGPoint(x: xAxis.x + dx, y: xAxis.y + dy)
            result.yAxis = CGPoint(x: yAxis.x + dx, y: yAxis.y + dy)
        case .xAxis: result.xAxis = point
        case .yAxis: result.yAxis = point
        }
        return result
    }

    public func translated(by delta: CGPoint) -> AffineTriangle {
        moving(.origin, to: CGPoint(x: origin.x + delta.x, y: origin.y + delta.y))
    }

    public func point(_ vertex: Vertex) -> CGPoint {
        switch vertex {
        case .origin: origin
        case .xAxis: xAxis
        case .yAxis: yAxis
        }
    }

    public enum Vertex: CaseIterable, Sendable {
        case origin, xAxis, yAxis

        public var label: String {
            switch self {
            case .origin: "O"
            case .xAxis: "X"
            case .yAxis: "Y"
            }
        }
    }
}
