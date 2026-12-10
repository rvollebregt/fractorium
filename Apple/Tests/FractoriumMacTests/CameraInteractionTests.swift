import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

struct CameraInteractionTests {
    private let first = CameraState(centerX: 0, centerY: 0, scale: 100, rotate: 0)
    private let second = CameraState(centerX: 1, centerY: 2, scale: 150, rotate: 30)

    @Test func beginKeepsTheFirstCameraUntilFinished() {
        var interaction = CameraInteraction()
        #expect(interaction.begin(from: first) == first)
        #expect(interaction.begin(from: second) == first)
        #expect(interaction.isActive)
    }

    @Test func finishReportsStartAndLatestCamera() {
        var interaction = CameraInteraction()
        _ = interaction.begin(from: first, mode: .rotateScale, anchor: CGPoint(x: 5, y: 6))
        interaction.record(second)
        let change = interaction.finish()
        #expect(change?.from == first)
        #expect(change?.to == second)
        #expect(!interaction.isActive)
    }

    @Test func finishWithoutChangeReportsNothing() {
        var interaction = CameraInteraction()
        _ = interaction.begin(from: first)
        #expect(interaction.finish() == nil)
    }

    @Test func beginResetsScrollAccumulators() {
        var interaction = CameraInteraction()
        _ = interaction.begin(from: first)
        interaction.scrollMagnification = 3
        interaction.scrollTranslation = CGSize(width: 9, height: 9)
        _ = interaction.finish()
        _ = interaction.begin(from: second, mode: .rotateScale, anchor: CGPoint(x: 1, y: 2))
        #expect(interaction.scrollMagnification == 1)
        #expect(interaction.scrollTranslation == .zero)
        #expect(interaction.mode == .rotateScale)
        #expect(interaction.anchor == CGPoint(x: 1, y: 2))
    }
}

@MainActor
struct OriginalCameraTests {
    @Test func documentRemembersCameraAtOpen() {
        let document = FlameDocument()
        let id = document.library.items[0].id
        let original = document.originalCameras[id]
        document.setLive(.scale, to: 999, for: id)
        #expect(original != nil)
        #expect(document.originalCameras[id] == original)
        #expect(document.originalCameras[id]?.scale != 999)
    }
}
