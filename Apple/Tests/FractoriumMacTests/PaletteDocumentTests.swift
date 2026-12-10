import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

@MainActor
struct PaletteDocumentTests {
    private let document = FlameDocument()
    private let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.groupsByEvent = false
        return manager
    }()
    private let flat = Palette(name: "Flat", colors: Array(repeating: SIMD4(0.3, 0.6, 0.9, 1), count: 256))

    private var itemID: FlameItem.ID { document.library.items[0].id }

    @Test func stateStartsFromFlamePalette() {
        let state = document.paletteState(for: itemID)
        #expect(state?.base == document.flame(for: itemID)?.palette)
        #expect(state?.adjustment.isNone == true)
    }

    @Test func choosingPaletteRecolorsFlameAndUndoes() {
        let original = document.flame(for: itemID)!.palette
        undoManager.beginUndoGrouping()
        document.replacePalette(with: PaletteState(base: flat), for: itemID, actionName: "Choose Palette", undoManager: undoManager)
        undoManager.endUndoGrouping()
        #expect(document.flame(for: itemID)?.palette == flat)
        undoManager.undo()
        #expect(document.flame(for: itemID)?.palette == original)
        #expect(document.paletteState(for: itemID)?.base == original)
    }

    @Test func adjustmentKeepsBaseAndUndoRestoresSlider() {
        let start = document.paletteState(for: itemID)!
        let adjusted = start.setting(.hue, to: 90)
        document.setPaletteLive(adjusted, for: itemID)
        #expect(document.paletteState(for: itemID)?.base == start.base)
        undoManager.beginUndoGrouping()
        document.commitPalette(from: start, for: itemID, actionName: "Hue", undoManager: undoManager)
        undoManager.endUndoGrouping()
        undoManager.undo()
        #expect(document.paletteState(for: itemID)?.adjustment.hue == 0)
    }

    @Test func paletteChangeRequestsFullRender() {
        document.setPaletteLive(PaletteState(base: flat), for: itemID)
        #expect(document.takePendingImpact() == .fullRender)
    }
}

@MainActor
struct CurveDocumentTests {
    private let document = FlameDocument()

    private var itemID: FlameItem.ID { document.library.items[0].id }

    @Test func curveEditOnlyReaccumulates() {
        var flame = document.flame(for: itemID)!
        flame.setCurvePoints([CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0.7), CGPoint(x: 1, y: 1)], channel: .overall)
        document.setFlameLive(flame, for: itemID, impact: .accumOnly)
        #expect(document.takePendingImpact() == .accumOnly)
    }

    @Test func curveUndoRestoresPoints() {
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        let original = document.flame(for: itemID)!.curvePoints(.red)
        var flame = document.flame(for: itemID)!
        flame.setCurvePoints([CGPoint(x: 0, y: 0.2), CGPoint(x: 1, y: 0.9)], channel: .red)
        undoManager.beginUndoGrouping()
        document.replaceFlame(with: flame, for: itemID, actionName: "Red Curve", impact: .accumOnly, undoManager: undoManager)
        undoManager.endUndoGrouping()
        undoManager.undo()
        #expect(document.flame(for: itemID)!.curvePoints(.red) == original)
    }
}
