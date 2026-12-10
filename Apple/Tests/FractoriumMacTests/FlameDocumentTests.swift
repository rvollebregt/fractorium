import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

@MainActor
struct FlameDocumentTests {
    private let document = FlameDocument()
    private let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.groupsByEvent = false
        return manager
    }()

    private var itemID: FlameItem.ID { document.library.items[0].id }

    private func value(_ parameter: FlameParameter) -> Double {
        document.library.value(of: parameter, for: itemID)!
    }

    private func grouped(_ action: () -> Void) {
        undoManager.beginUndoGrouping()
        action()
        undoManager.endUndoGrouping()
    }

    @Test func liveChangesUpdateValueWithoutUndo() {
        document.setLive(.gamma, to: 3.5, for: itemID)
        #expect(value(.gamma) == 3.5)
        #expect(!undoManager.canUndo)
    }

    @Test func commitCanBeUndoneAndRedone() {
        let original = value(.gamma)
        grouped { document.commit(.gamma, from: original, to: 3.5, for: itemID, undoManager: undoManager) }
        #expect(value(.gamma) == 3.5)
        undoManager.undo()
        #expect(value(.gamma) == original)
        undoManager.redo()
        #expect(value(.gamma) == 3.5)
    }

    @Test func dragIsOneUndoStepBackToItsStart() {
        let original = value(.brightness)
        document.setLive(.brightness, to: 5, for: itemID)
        document.setLive(.brightness, to: 6, for: itemID)
        grouped { document.commit(.brightness, from: original, to: 7, for: itemID, undoManager: undoManager) }
        undoManager.undo()
        #expect(value(.brightness) == original)
        #expect(!undoManager.canUndo)
    }

    @Test func undoIsNamedAfterTheParameter() {
        grouped { document.commit(.vibrancy, from: value(.vibrancy), to: 1.5, for: itemID, undoManager: undoManager) }
        #expect(undoManager.undoActionName == "Vibrancy")
    }

    @Test func unchangedCommitRegistersNothing() {
        let current = value(.zoom)
        document.commit(.zoom, from: current, to: current, for: itemID, undoManager: undoManager)
        #expect(!undoManager.canUndo)
    }

    @Test func pendingImpactIsTheStrongestSinceLastRead() {
        document.setLive(.gamma, to: 2.2, for: itemID)
        document.setLive(.brightness, to: 2.2, for: itemID)
        #expect(document.takePendingImpact() == .filterAndAccum)
        document.setLive(.centerX, to: 0.5, for: itemID)
        document.setLive(.vibrancy, to: 0.5, for: itemID)
        #expect(document.takePendingImpact() == .fullRender)
        #expect(document.takePendingImpact() == nil)
    }

    @Test func revisionCountsEffectiveChangesOnly() {
        let start = document.revision
        document.setLive(.gamma, to: 2.5, for: itemID)
        document.setLive(.gamma, to: 2.5, for: itemID)
        #expect(document.revision == start + 1)
    }

    @Test func cameraCommitUndoesAsOneStep() {
        let before = CameraState(flame: document.library.items[0].flame)
        let after = CameraState(centerX: 0.3, centerY: -0.2, scale: before.scale * 2, rotate: 45)
        document.setCameraLive(after, for: itemID)
        grouped { document.commitCamera(from: before, to: after, for: itemID, undoManager: undoManager) }
        #expect(undoManager.undoActionName == "Camera")
        undoManager.undo()
        #expect(CameraState(flame: document.library.items[0].flame) == before)
    }
}
