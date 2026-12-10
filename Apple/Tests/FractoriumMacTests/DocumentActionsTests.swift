import Foundation
import FractoriumCore
import SwiftUI
import Testing
@testable import Fractorium

@MainActor
final class SelectionBox {
    var value: FlameItem.ID?
}

@MainActor
struct DocumentActionsTests {
    private let document = FlameDocument()
    private let selection = SelectionBox()
    private let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.groupsByEvent = false
        return manager
    }()

    private func actions(selectedXform: Int = 0) -> DocumentActions {
        if selection.value == nil { selection.value = document.library.items.first?.id }
        let box = selection
        return DocumentActions(
            document: document,
            selection: Binding(get: { box.value }, set: { box.value = $0 }),
            selectedXform: selectedXform, undoManager: undoManager,
            showRender: {}, showInfo: {}, togglePanel: { _ in })
    }

    private func grouped(_ action: () -> Void) {
        undoManager.beginUndoGrouping()
        action()
        undoManager.endUndoGrouping()
    }

    private var count: Int { document.library.items.count }

    @Test func newRandomFlameIsAddedAndSelected() {
        let actions = actions()
        grouped { actions.newRandomFlame() }
        #expect(count == 2)
        #expect(selection.value == document.library.items[1].id)
        undoManager.undo()
        #expect(count == 1)
    }

    @Test func deleteSelectsNeighborAndUndoRestores() {
        let actions = actions()
        grouped { actions.newRandomFlame() }
        let deleted = selection.value
        grouped { actions.deleteFlame() }
        #expect(count == 1)
        #expect(selection.value == document.library.items[0].id)
        undoManager.undo()
        #expect(document.library.items.contains { $0.id == deleted })
    }

    @Test func lastFlameCannotBeDeleted() {
        actions().deleteFlame()
        #expect(count == 1)
    }

    @Test func duplicateAndRename() {
        let actions = actions()
        grouped { actions.duplicateFlame() }
        #expect(count == 2)
        let copy = selection.value!
        grouped { actions.renameFlame(copy, to: "Renamed") }
        #expect(document.flame(for: copy)?.name == "Renamed")
    }

    @Test func copyAndPasteTransform() {
        let actions = actions()
        let before = document.flame(for: selection.value!)!.xformCount
        actions.copyTransform()
        grouped { actions.pasteTransform() }
        #expect(document.flame(for: selection.value!)!.xformCount == before + 1)
    }

    @Test func mutateAndSymmetryAreUndoable() {
        let actions = actions()
        let original = document.flame(for: selection.value!)!.xml
        grouped { actions.addSymmetry(.rotational) }
        #expect(document.flame(for: selection.value!)!.xml != original)
        undoManager.undo()
        #expect(document.flame(for: selection.value!)!.xml == original)
        grouped { actions.mutate(.allCoefficients) }
        #expect(undoManager.undoActionName == "Mutate All Coefficients")
    }

    @Test func crossCreatesANewFlame() {
        let actions = actions()
        grouped { actions.newRandomFlame() }
        grouped { actions.crossWithNext(.alternate) }
        #expect(count == 3)
    }

    @Test func rotationSequenceAppendsFrames() {
        let actions = actions()
        grouped { actions.rotationSequence(frames: 12) }
        #expect(count == 13)
    }

    @Test func importAddsFlamesFromFiles() {
        let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Data/examples/b33rheart_sierpinski.flame")
        let actions = actions()
        grouped { actions.importFiles([examples]) }
        #expect(count == 8)
    }

    @Test func openExampleAddsItsFlamesToThisWindowAsOneUndoStep() throws {
        let example = try #require(ExampleLibrary.files().first { $0.url.lastPathComponent == "b33rheart_sierpinski.flame" })
        let actions = actions()
        grouped { actions.openExample(example) }
        #expect(count == 8)
        #expect(undoManager.undoActionName == "Open B33rheart sierpinski")
        undoManager.undo()
        #expect(count == 1)
    }

    @Test func newDocumentStartsWithARandomFlame() {
        #expect(document.library.items[0].flame.name == "Random flame")
        #expect(document.library.items[0].flame.xformCount > 0)
    }

    @Test func flameInfoSummarizesTheFlame() {
        let info = FlameInfo(flame: document.library.items[0].flame)
        #expect(!info.variations.isEmpty)
        #expect(info.size == "1280 × 720")
    }
}
