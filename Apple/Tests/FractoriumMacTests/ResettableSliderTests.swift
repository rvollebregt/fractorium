import AppKit
import Testing
@testable import Fractorium

@MainActor
struct ResettableSliderTests {
    private func mouseDown(clickCount: Int) -> NSEvent {
        NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                           eventNumber: 0, clickCount: clickCount, pressure: 1)!
    }

    @Test func doubleClickIsReportedWithoutStartingADrag() {
        let slider = DoubleClickSlider(value: 0.5, minValue: 0, maxValue: 1, target: nil, action: nil)
        var doubleClicks = 0, drags = 0
        slider.onDoubleClick = { doubleClicks += 1 }
        slider.onBegan = { drags += 1 }
        slider.mouseDown(with: mouseDown(clickCount: 2))
        #expect(doubleClicks == 1)
        #expect(drags == 0)
    }

    @Test func resetAppliesTheValueBeforeRegisteringTheCommit() {
        var calls: [String] = []
        SliderCommit.apply(from: 0.8, to: 0.3, live: { calls.append("live \($0)") }, commit: { calls.append("commit \($0)→\($1)") })
        #expect(calls == ["live 0.3", "commit 0.8→0.3"])
    }

    @Test func inkSliderResetChangesTheStyleAndIsUndoable() {
        let document = FlameDocument()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        let itemID = document.library.items[0].id
        let editing = InkEditing(document: document, itemID: itemID, undoManager: undoManager)
        let slider = InkSlider.all.first { $0.config.label == "Definition" }!
        editing.live { $0.definition = 1.2 }
        undoManager.beginUndoGrouping()
        SliderCommit.apply(from: 1.2, to: slider.config.defaultValue!, live: { value in editing.live { $0.definition = value } },
                           commit: { start, _ in editing.commit("Definition") { $0.definition = start } })
        undoManager.endUndoGrouping()
        #expect(abs(document.flame(for: itemID)!.ink.definition - 0.5) < 0.0001)
        undoManager.undo()
        #expect(abs(document.flame(for: itemID)!.ink.definition - 1.2) < 0.0001)
    }
}
