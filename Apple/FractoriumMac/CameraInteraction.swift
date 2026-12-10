import CoreGraphics
import FractoriumCore

struct CameraInteraction {
    enum Mode: Equatable {
        case pan
        case rotateScale
    }

    private(set) var start: CameraState?
    private(set) var latest: CameraState?
    private(set) var mode: Mode = .pan
    private(set) var anchor: CGPoint = .zero
    var scrollTranslation: CGSize = .zero
    var scrollMagnification: Double = 1

    var isActive: Bool { start != nil }

    mutating func begin(from camera: CameraState, mode: Mode = .pan, anchor: CGPoint = .zero) -> CameraState {
        if let start { return start }
        start = camera
        self.mode = mode
        self.anchor = anchor
        scrollTranslation = .zero
        scrollMagnification = 1
        return camera
    }

    mutating func record(_ camera: CameraState) {
        latest = camera
    }

    mutating func finish() -> (from: CameraState, to: CameraState)? {
        defer { self = CameraInteraction() }
        guard let start, let latest else { return nil }
        return (start, latest)
    }
}
