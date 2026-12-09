import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

@MainActor
struct FlameUndoTests {
    private let document = FlameDocument()
    private let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.groupsByEvent = false
        return manager
    }()

    private var itemID: FlameItem.ID { document.library.items[0].id }
    private var xformCount: Int { document.flame(for: itemID)!.xformCount }

    private func grouped(_ action: () -> Void) {
        undoManager.beginUndoGrouping()
        action()
        undoManager.endUndoGrouping()
    }

    @Test func transformEditUndoesAndRedoes() {
        let before = xformCount
        grouped { document.edit(itemID, actionName: "Add Transform", undoManager: undoManager) { _ = $0.addXform() } }
        #expect(xformCount == before + 1)
        #expect(undoManager.undoActionName == "Add Transform")
        undoManager.undo()
        #expect(xformCount == before)
        undoManager.redo()
        #expect(xformCount == before + 1)
    }

    @Test func liveFlameChangeHasNoUndoUntilCommitted() {
        var flame = document.flame(for: itemID)!
        _ = flame.addXform()
        let before = document.flame(for: itemID)!
        document.setFlameLive(flame, for: itemID)
        #expect(!undoManager.canUndo)
        grouped { document.commitFlame(from: before, for: itemID, actionName: "Move Transform", undoManager: undoManager) }
        undoManager.undo()
        #expect(xformCount == before.xformCount)
    }

    @Test func flameChangesRequestFullRender() {
        var flame = document.flame(for: itemID)!
        _ = flame.addXform()
        document.setFlameLive(flame, for: itemID)
        #expect(document.takePendingImpact() == .fullRender)
    }
}
