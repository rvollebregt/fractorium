import CoreGraphics
import Foundation

public struct CameraState: Equatable, Sendable {
    public var centerX: Double
    public var centerY: Double
    public var scale: Double
    public var rotate: Double
    public var zoom: Double

    public init(centerX: Double, centerY: Double, scale: Double, rotate: Double, zoom: Double = 0) {
        self.centerX = centerX
        self.centerY = centerY
        self.scale = scale
        self.rotate = rotate
        self.zoom = zoom
    }

    public init(flame: Flame) {
        self.init(centerX: flame[.centerX], centerY: flame[.centerY], scale: flame[.scale], rotate: flame[.rotate], zoom: flame[.zoom])
    }

    public var pixelsPerUnit: Double { scale * pow(2, zoom) }

    public var edits: [(FlameParameter, Double)] {
        [(.centerX, centerX), (.centerY, centerY), (.scale, scale), (.rotate, rotate), (.zoom, zoom)]
    }
}

public enum CameraGesture {
    public static let minimumScale = 1.0

    public static func panned(_ start: CameraState, byScreenDelta delta: CGSize, displayScale: Double) -> CameraState {
        guard displayScale > 0, start.pixelsPerUnit > 0 else { return start }
        let worldX = -Double(delta.width) / (start.pixelsPerUnit * displayScale)
        let worldY = -Double(delta.height) / (start.pixelsPerUnit * displayScale)
        let radians = -start.rotate * .pi / 180
        var result = start
        result.centerX = start.centerX + worldX * cos(radians) - worldY * sin(radians)
        result.centerY = start.centerY + worldX * sin(radians) + worldY * cos(radians)
        return result
    }

    public static let maximumZoom = 25.0

    public static func zoomed(_ start: CameraState, by magnification: Double) -> CameraState {
        guard magnification > 0 else { return start }
        var result = start
        let zoom = start.zoom + log2(magnification)
        if zoom >= 0 {
            result.zoom = min(zoom, maximumZoom)
        } else {
            result.zoom = 0
            result.scale = max(minimumScale, start.scale * pow(2, zoom))
        }
        return result
    }

    public static func rotated(_ start: CameraState, byDegrees degrees: Double) -> CameraState {
        var result = start
        result.rotate = normalizedDegrees(start.rotate + degrees)
        return result
    }

    public static let wheelZoomBase = 1.1
    public static let buttonZoomFactor = 1.25

    public static func wheelMagnification(forDelta delta: Double) -> Double {
        pow(wheelZoomBase, delta)
    }

    public static func rotatedAndScaled(_ start: CameraState, from startPoint: CGPoint, to currentPoint: CGPoint, around center: CGPoint) -> CameraState {
        let startVector = CGVector(dx: startPoint.x - center.x, dy: startPoint.y - center.y)
        let currentVector = CGVector(dx: currentPoint.x - center.x, dy: currentPoint.y - center.y)
        let startLength = hypot(startVector.dx, startVector.dy)
        guard startLength > 1 else { return start }
        let degrees = Double(atan2(currentVector.dy, currentVector.dx) - atan2(startVector.dy, startVector.dx)) * 180 / .pi
        let ratio = Double(hypot(currentVector.dx, currentVector.dy) / startLength)
        return zoomed(rotated(start, byDegrees: degrees), by: max(ratio, 0.01))
    }

    public static func zoomPercentage(of camera: CameraState, relativeTo original: CameraState) -> Int {
        guard original.pixelsPerUnit > 0 else { return 100 }
        return Int((camera.pixelsPerUnit / original.pixelsPerUnit * 100).rounded())
    }

    public static func displayScale(imageSize: CGSize, flameWidth: Int, in container: CGSize) -> Double {
        guard imageSize.width > 0, imageSize.height > 0, flameWidth > 0 else { return 0 }
        let fit = min(container.width / imageSize.width, container.height / imageSize.height)
        return Double(fit * imageSize.width) / Double(flameWidth)
    }

    static func normalizedDegrees(_ degrees: Double) -> Double {
        let wrapped = degrees.truncatingRemainder(dividingBy: 360)
        if wrapped > 180 { return wrapped - 360 }
        if wrapped <= -180 { return wrapped + 360 }
        return wrapped
    }
}
