import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

@MainActor
struct InkEditingTests {
    private let document = FlameDocument()
    private let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.groupsByEvent = false
        return manager
    }()

    private var itemID: FlameItem.ID { document.library.items[0].id }
    private var editing: InkEditing { InkEditing(document: document, itemID: itemID, undoManager: undoManager) }
    private var style: InkStyle { document.flame(for: itemID)!.ink }

    private func grouped(_ action: () -> Void) {
        undoManager.beginUndoGrouping()
        action()
        undoManager.endUndoGrouping()
    }

    @Test func switchingToInkIsUndoable() {
        grouped { editing.apply("Ink Mode") { $0.enabled = true } }
        #expect(style.enabled)
        #expect(undoManager.undoActionName == "Ink Mode")
        undoManager.undo()
        #expect(style.enabled == false)
    }

    @Test func sliderDragIsOneUndoStepBackToItsStart() {
        let start = style.definition
        editing.live { $0.definition = 0.8 }
        editing.live { $0.definition = 1.1 }
        #expect(!undoManager.canUndo)
        grouped { editing.commit("Definition") { $0.definition = start } }
        #expect(abs(style.definition - 1.1) < 0.0001)
        undoManager.undo()
        #expect(abs(style.definition - start) < 0.0001)
    }

    @Test func presetSetsToneAndKeepsInkColors() {
        grouped { editing.apply("Ink Colors") { $0.colorSource = .glowHue } }
        grouped { editing.apply("Sumi Ink") { $0 = InkPreset.sumi.applied(to: $0) } }
        #expect(style.enabled)
        #expect(style.colorSource == .glowHue)
        #expect(abs(style.cores - 0.5) < 0.0001)
    }

    @Test func inkEditsUseFilterAndAccumulation() {
        _ = document.takePendingImpact()
        editing.live { $0.grain = 0.3 }
        #expect(document.takePendingImpact() == .filterAndAccum)
    }
}
