import CoreGraphics
import Foundation
import Testing
@testable import FractoriumCore

extension EngineTests {
    @Suite struct ParameterEdits {
        private func library() throws -> FlameLibrary {
            try Fixtures.startEngine()
            return try FlameLibrary(data: Data(contentsOf: TestPaths.exampleFile))
        }

        @Test func applyChangesOnlyTheTargetFlame() throws {
            var library = try library()
            let target = library.items[4].id
            let other = library.items[3].flame[.gamma]
            let applied = library.apply(ParameterEdit(itemID: target, parameter: .gamma, oldValue: 1.85, newValue: 3))
            #expect(applied)
            #expect(library.value(of: .gamma, for: target) == 3)
            #expect(library.items[3].flame[.gamma] == other)
        }

        @Test func inverseRestoresOriginalValue() throws {
            var library = try library()
            let target = library.items[4].id
            let edit = ParameterEdit(itemID: target, parameter: .brightness, oldValue: 9.6, newValue: 2)
            library.apply(edit)
            library.apply(edit.inverse)
            #expect(library.value(of: .brightness, for: target) == 9.6)
        }

        @Test func applyReportsMissingFlame() throws {
            var library = try library()
            let applied = library.apply(ParameterEdit(itemID: UUID(), parameter: .gamma, oldValue: 1, newValue: 2))
            #expect(!applied)
        }

        @Test func noChangeIsDetected() {
            #expect(ParameterEdit(itemID: UUID(), parameter: .zoom, oldValue: 1, newValue: 1).isNoChange)
        }

        @Test(arguments: [FlameParameter.gamma, .gammaThreshold, .vibrancy, .highlightPower, .spatialFilterRadius])
        func colorTweaksOnlyReaccumulate(parameter: FlameParameter) {
            #expect(parameter.renderImpact(from: 1, to: 2) == .accumOnly)
        }

        @Test(arguments: [FlameParameter.brightness, .deMinRadius, .deMaxRadius, .deCurve])
        func filterSettingsRefilter(parameter: FlameParameter) {
            #expect(parameter.renderImpact(from: 1, to: 2) == .filterAndAccum)
        }

        @Test(arguments: [FlameParameter.centerX, .centerY, .scale, .zoom, .rotate, .supersample])
        func cameraChangesRestart(parameter: FlameParameter) {
            #expect(parameter.renderImpact(from: 1, to: 2) == .fullRender)
        }

        @Test func raisingQualityKeepsIterating() {
            #expect(FlameParameter.quality.renderImpact(from: 100, to: 200) == .keepIterating)
            #expect(FlameParameter.quality.renderImpact(from: 200, to: 100) == .fullRender)
        }

        @Test func centerYIsWrittenToXml() throws {
            var flame = try Fixtures.etherealPassage()
            flame[.centerY] = 0.75
            #expect(flame.xml.contains("center=\"0.042241 0.75\""))
        }
    }

    @Suite struct Gestures {
        private let start = CameraState(centerX: 1, centerY: 2, scale: 100, rotate: 0)

        @Test func dragMovesCenterOppositeToDrag() {
            let moved = CameraGesture.panned(start, byScreenDelta: CGSize(width: 50, height: -100), displayScale: 0.5)
            #expect(abs(moved.centerX - 0) < 1e-9)
            #expect(abs(moved.centerY - 4) < 1e-9)
            #expect(moved.scale == start.scale)
        }

        @Test func dragFollowsRotation() {
            var rotated = start
            rotated.rotate = 90
            let moved = CameraGesture.panned(rotated, byScreenDelta: CGSize(width: 100, height: 0), displayScale: 1)
            #expect(abs(moved.centerX - 1) < 1e-9)
            #expect(abs(moved.centerY - 3) < 1e-9)
        }

        @Test func dragWithoutDisplayScaleDoesNothing() {
            #expect(CameraGesture.panned(start, byScreenDelta: CGSize(width: 10, height: 10), displayScale: 0) == start)
        }

        @Test func zoomingInRaisesZoomAndKeepsScale() {
            let zoomed = CameraGesture.zoomed(start, by: 4)
            #expect(zoomed.zoom == 2)
            #expect(zoomed.scale == start.scale)
        }

        @Test func zoomingOutBelowZeroReducesScale() {
            var zoomedIn = start
            zoomedIn.zoom = 1
            let out = CameraGesture.zoomed(zoomedIn, by: 0.25)
            #expect(out.zoom == 0)
            #expect(abs(out.scale - 50) < 1e-9)
            #expect(CameraGesture.zoomed(start, by: 0.000_001).scale == CameraGesture.minimumScale)
        }

        @Test func zoomStopsAtTheMaximum() {
            #expect(CameraGesture.zoomed(start, by: pow(2, 40)).zoom == CameraGesture.maximumZoom)
        }

        @Test func panningAccountsForZoom() {
            var zoomedIn = start
            zoomedIn.zoom = 1
            let moved = CameraGesture.panned(zoomedIn, byScreenDelta: CGSize(width: 100, height: 0), displayScale: 1)
            #expect(abs(moved.centerX - 0.5) < 1e-9)
        }

        @Test func rotationWrapsIntoHalfTurns() {
            #expect(CameraGesture.rotated(start, byDegrees: 30).rotate == 30)
            var turned = start
            turned.rotate = 170
            #expect(CameraGesture.rotated(turned, byDegrees: 20).rotate == -170)
        }

        @Test func displayScaleUsesAspectFit() {
            let scale = CameraGesture.displayScale(imageSize: CGSize(width: 1280, height: 720), flameWidth: 1280, in: CGSize(width: 640, height: 720))
            #expect(scale == 0.5)
        }

        @Test func cameraStateReadsFlame() throws {
            let camera = CameraState(flame: try Fixtures.etherealPassage())
            #expect(camera.centerX == 0.042241)
            #expect(camera.scale == 1578.63)
            #expect(camera.edits.count == 5)
        }
    }
}

extension EngineTests {
    @Suite struct RenderLevels {
        private func finishedRenderer(for flame: Flame) throws -> FlameRenderer {
            let renderer = try FlameRenderer(kind: .cpu)
            renderer.setFlame(flame, impact: .fullRender)
            var pass = try renderer.step(subBatches: 4)
            var steps = 1
            while !pass.finished && steps < 500 {
                pass = try renderer.step(subBatches: 4)
                steps += 1
            }
            #expect(pass.finished)
            return renderer
        }

        private func flame() throws -> Flame {
            var flame = try PreviewWaiting.smallFlame()
            flame[.quality] = 200
            return flame
        }

        @Test func gammaChangeFinishesWithoutIterating() throws {
            var edited = try flame()
            let renderer = try finishedRenderer(for: edited)
            edited[.gamma] = 3
            renderer.setFlame(edited, impact: FlameParameter.gamma.renderImpact(from: 1.85, to: 3))
            let pass = try renderer.step(subBatches: 1)
            #expect(pass.finished)
            #expect(pass.progress == 1)
        }

        @Test func cameraChangeIteratesAgain() throws {
            var edited = try flame()
            let renderer = try finishedRenderer(for: edited)
            edited[.centerX] = 0.5
            renderer.setFlame(edited, impact: FlameParameter.centerX.renderImpact(from: 0, to: 0.5))
            let pass = try renderer.step(subBatches: 1)
            #expect(!pass.finished)
            #expect(pass.progress < 1)
        }
    }
}

struct CanvasControlTests {
    private let start = CameraState(centerX: 0, centerY: 0, scale: 100, rotate: 0)
    private let center = CGPoint(x: 100, y: 100)

    @Test func wheelUpZoomsInAndDownZoomsOut() {
        #expect(CameraGesture.wheelMagnification(forDelta: 1) > 1)
        #expect(CameraGesture.wheelMagnification(forDelta: -1) < 1)
        #expect(CameraGesture.wheelMagnification(forDelta: 0) == 1)
    }

    @Test func dragAwayFromCenterScalesUp() {
        let result = CameraGesture.rotatedAndScaled(start, from: CGPoint(x: 150, y: 100), to: CGPoint(x: 200, y: 100), around: center)
        #expect(abs(result.zoom - 1) < 1e-9)
        #expect(abs(result.scale - 100) < 1e-9)
        #expect(abs(result.rotate) < 1e-9)
    }

    @Test func dragAroundCenterRotatesWithoutScaling() {
        let result = CameraGesture.rotatedAndScaled(start, from: CGPoint(x: 150, y: 100), to: CGPoint(x: 100, y: 150), around: center)
        #expect(abs(result.zoom) < 1e-9)
        #expect(abs(result.rotate - 90) < 1e-9)
    }

    @Test func dragStartingOnCenterIsIgnored() {
        #expect(CameraGesture.rotatedAndScaled(start, from: center, to: CGPoint(x: 300, y: 300), around: center) == start)
    }

    @Test func zoomPercentageIsRelativeToOriginal() {
        var zoomed = start
        zoomed.scale = 250
        #expect(CameraGesture.zoomPercentage(of: zoomed, relativeTo: start) == 250)
        zoomed.zoom = 1
        #expect(CameraGesture.zoomPercentage(of: zoomed, relativeTo: start) == 500)
        #expect(CameraGesture.zoomPercentage(of: start, relativeTo: start) == 100)
    }
}

extension EngineTests {
    @Suite struct CanvasDirection {
        private static let sierpinski = TestPaths.repositoryRoot.appending(path: "Data/examples/b33rheart_sierpinski.flame")

        private func centroid(_ image: RenderedImage) -> CGPoint {
            var sum = CGPoint.zero
            var total = 0.0
            for index in stride(from: 0, to: image.rgba.count, by: 4) {
                let brightness = Double(image.rgba[index]) + Double(image.rgba[index + 1]) + Double(image.rgba[index + 2])
                let pixel = index / 4
                sum.x += brightness * Double(pixel % image.width)
                sum.y += brightness * Double(pixel / image.width)
                total += brightness
            }
            return CGPoint(x: sum.x / total, y: sum.y / total)
        }

        private func contentShift(rotate: Double, drag: CGSize) throws -> CGSize {
            try Fixtures.startEngine()
            var flame = try FlameFileIO.load(from: Self.sierpinski)[0].fitted(within: 200)
            flame[.quality] = 40
            flame[.rotate] = rotate
            var panned = flame
            CameraGesture.panned(CameraState(flame: flame), byScreenDelta: drag, displayScale: 1).edits.forEach { panned[$0.0] = $0.1 }
            let renderer = try FlameRenderer(kind: .cpu)
            let before = centroid(try renderer.render(flame))
            let after = centroid(try renderer.render(panned))
            return CGSize(width: after.x - before.x, height: after.y - before.y)
        }

        @Test(arguments: [0.0, 90.0, 194.4, 270.0])
        func contentFollowsDragRight(rotate: Double) throws {
            let shift = try contentShift(rotate: rotate, drag: CGSize(width: 12, height: 0))
            #expect(shift.width > 6)
            #expect(abs(shift.height) < 4)
        }

        @Test(arguments: [0.0, 90.0, 194.4, 270.0])
        func contentFollowsDragDown(rotate: Double) throws {
            let shift = try contentShift(rotate: rotate, drag: CGSize(width: 0, height: 12))
            #expect(shift.height > 6)
            #expect(abs(shift.width) < 4)
        }
    }
}
