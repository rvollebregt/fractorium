import CoreGraphics
import Testing
@testable import FractoriumCore

struct CanvasMappingTests {
    private func mapping(rotate: Double) -> CanvasMapping {
        CanvasMapping(canvasCenter: CGPoint(x: 100, y: 50), worldCenter: CGPoint(x: 1, y: 2), pixelsPerUnit: 10, rotateDegrees: rotate)
    }

    @Test func worldCenterMapsToCanvasCenter() {
        #expect(mapping(rotate: 37).screenPoint(forWorld: CGPoint(x: 1, y: 2)) == CGPoint(x: 100, y: 50))
    }

    @Test func positiveWorldXPointsRightWithoutRotation() {
        let point = mapping(rotate: 0).screenPoint(forWorld: CGPoint(x: 2, y: 2))
        #expect(abs(point.x - 110) < 1e-9)
        #expect(abs(point.y - 50) < 1e-9)
    }

    @Test func quarterTurnPointsWorldXDown() {
        let point = mapping(rotate: 90).screenPoint(forWorld: CGPoint(x: 2, y: 2))
        #expect(abs(point.x - 100) < 1e-9)
        #expect(abs(point.y - 60) < 1e-9)
    }

    @Test(arguments: [0.0, 45.0, 194.4, -120.0])
    func screenAndWorldRoundTrip(rotate: Double) {
        let map = mapping(rotate: rotate)
        let world = CGPoint(x: -0.4, y: 3.25)
        let back = map.worldPoint(forScreen: map.screenPoint(forWorld: world))
        #expect(abs(back.x - world.x) < 1e-9)
        #expect(abs(back.y - world.y) < 1e-9)
    }
}

struct AffineTriangleTests {
    private let affine = Affine(a: 0.5, b: -0.2, c: 1, d: 0.3, e: 0.8, f: -1)

    private func close(_ lhs: Double, _ rhs: Double) -> Bool {
        abs(lhs - rhs) < 1e-12
    }

    private func close(_ lhs: Affine, _ rhs: Affine) -> Bool {
        close(lhs.a, rhs.a) && close(lhs.b, rhs.b) && close(lhs.c, rhs.c) && close(lhs.d, rhs.d) && close(lhs.e, rhs.e) && close(lhs.f, rhs.f)
    }

    @Test func triangleRoundTripsAffine() {
        #expect(close(AffineTriangle(affine).affine, affine))
    }

    @Test func movingOriginTranslatesTheWholeTriangle() {
        let moved = AffineTriangle(affine).moving(.origin, to: CGPoint(x: 2, y: 0)).affine
        #expect(close(moved, Affine(a: affine.a, b: affine.b, c: 2, d: affine.d, e: affine.e, f: 0)))
    }

    @Test func translatingMovesOnlyTheOffset() {
        let start = AffineTriangle(affine)
        let moved = start.translated(by: CGPoint(x: 0.5, y: -0.25)).affine
        #expect(abs(moved.c - (affine.c + 0.5)) < 1e-9 && abs(moved.f - (affine.f - 0.25)) < 1e-9)
        #expect([moved.a - affine.a, moved.b - affine.b, moved.d - affine.d, moved.e - affine.e].allSatisfy { abs($0) < 1e-9 })
    }

    @Test func movingXAxisChangesOnlyTheFirstColumn() {
        let moved = AffineTriangle(affine).moving(.xAxis, to: CGPoint(x: 3, y: 1)).affine
        #expect(close(moved, Affine(a: 2, b: affine.b, c: affine.c, d: 2, e: affine.e, f: affine.f)))
    }
}

struct AffineSpaceTests {
    @Test func unitPointsFitTheCanvas() {
        let mapping = CanvasMapping.affineSpace(canvasSize: CGSize(width: 800, height: 400))
        #expect(mapping.screenPoint(forWorld: .zero) == CGPoint(x: 400, y: 200))
        #expect(mapping.screenPoint(forWorld: CGPoint(x: 1, y: 1)) == CGPoint(x: 500, y: 300))
    }
}
