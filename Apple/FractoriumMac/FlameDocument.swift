import FractoriumCore
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let flame = UTType(exportedAs: "org.fractorium.flame", conformingTo: .xml)
}

final class FlameDocument: ReferenceFileDocument, @unchecked Sendable {
    static let readableContentTypes: [UTType] = [.flame, .xml]
    static let writableContentTypes: [UTType] = [.flame]

    @Published var library: FlameLibrary
    @Published private(set) var revision = 0
    private(set) var originalCameras: [FlameItem.ID: CameraState] = [:]
    private var paletteStates: [FlameItem.ID: PaletteState] = [:]
    private var pendingImpact: RenderImpact?

    init() {
        let started = (try? EngineSetup.start()) != nil
        library = started ? FlameLibrary(items: [FlameItem(flame: AppSettings.newRandomFlame())]) : .untitled()
        originalCameras = Self.cameras(of: library)
    }

    init(configuration: ReadConfiguration) throws {
        try EngineSetup.start()
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        library = try FlameLibrary(data: data)
        originalCameras = Self.cameras(of: library)
    }

    private static func cameras(of library: FlameLibrary) -> [FlameItem.ID: CameraState] {
        Dictionary(uniqueKeysWithValues: library.items.map { ($0.id, CameraState(flame: $0.flame)) })
    }

    func snapshot(contentType: UTType) throws -> FlameLibrary {
        library
    }

    func fileWrapper(snapshot: FlameLibrary, configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try snapshot.data())
    }

    func setLive(_ parameter: FlameParameter, to value: Double, for itemID: FlameItem.ID) {
        guard let current = library.value(of: parameter, for: itemID), current != value else { return }
        let edit = ParameterEdit(itemID: itemID, parameter: parameter, oldValue: current, newValue: value)
        library.apply(edit)
        pendingImpact = max(pendingImpact ?? edit.impact, edit.impact)
        revision += 1
    }

    func commit(_ parameter: FlameParameter, from start: Double, to end: Double, for itemID: FlameItem.ID, undoManager: UndoManager?) {
        setLive(parameter, to: end, for: itemID)
        guard start != end else { return }
        undoManager?.registerUndo(withTarget: self) { document in
            document.commit(parameter, from: end, to: start, for: itemID, undoManager: undoManager)
        }
        undoManager?.setActionName(ParameterGroup.spec(for: parameter)?.label ?? "Change")
    }

    func setCameraLive(_ camera: CameraState, for itemID: FlameItem.ID) {
        camera.edits.forEach { setLive($0.0, to: $0.1, for: itemID) }
    }

    func commitCamera(from start: CameraState, to end: CameraState, for itemID: FlameItem.ID, undoManager: UndoManager?) {
        zip(start.edits, end.edits).forEach { before, after in
            commit(before.0, from: before.1, to: after.1, for: itemID, undoManager: undoManager)
        }
        undoManager?.setActionName("Camera")
    }

    func flame(for itemID: FlameItem.ID) -> Flame? {
        library.item(withID: itemID)?.flame
    }

    func setFlameLive(_ flame: Flame, for itemID: FlameItem.ID, impact: RenderImpact = .fullRender) {
        guard library.replace(flame, for: itemID) else { return }
        pendingImpact = max(pendingImpact ?? impact, impact)
        revision += 1
    }

    func replaceFlame(with flame: Flame, for itemID: FlameItem.ID, actionName: String, impact: RenderImpact = .fullRender, undoManager: UndoManager?) {
        guard let before = self.flame(for: itemID) else { return }
        setFlameLive(flame, for: itemID, impact: impact)
        registerFlameUndo(restoring: before, for: itemID, actionName: actionName, impact: impact, undoManager: undoManager)
    }

    func commitFlame(from before: Flame, for itemID: FlameItem.ID, actionName: String, impact: RenderImpact = .fullRender, undoManager: UndoManager?) {
        registerFlameUndo(restoring: before, for: itemID, actionName: actionName, impact: impact, undoManager: undoManager)
    }

    func edit(_ itemID: FlameItem.ID, actionName: String, impact: RenderImpact = .fullRender, undoManager: UndoManager?, change: (inout Flame) -> Void) {
        guard var flame = self.flame(for: itemID) else { return }
        change(&flame)
        replaceFlame(with: flame, for: itemID, actionName: actionName, impact: impact, undoManager: undoManager)
    }

    private func registerFlameUndo(restoring before: Flame, for itemID: FlameItem.ID, actionName: String, impact: RenderImpact, undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { document in
            document.replaceFlame(with: before, for: itemID, actionName: actionName, impact: impact, undoManager: undoManager)
        }
        undoManager?.setActionName(actionName)
    }

    func paletteState(for itemID: FlameItem.ID) -> PaletteState? {
        paletteStates[itemID] ?? flame(for: itemID).map { PaletteState(base: $0.palette) }
    }

    func setPaletteLive(_ state: PaletteState, for itemID: FlameItem.ID) {
        guard var flame = flame(for: itemID) else { return }
        paletteStates[itemID] = state
        flame.palette = state.applied
        setFlameLive(flame, for: itemID)
    }

    func replacePalette(with state: PaletteState, for itemID: FlameItem.ID, actionName: String, undoManager: UndoManager?) {
        guard let before = paletteState(for: itemID) else { return }
        setPaletteLive(state, for: itemID)
        commitPalette(from: before, for: itemID, actionName: actionName, undoManager: undoManager)
    }

    func commitPalette(from before: PaletteState, for itemID: FlameItem.ID, actionName: String, undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { document in
            document.replacePalette(with: before, for: itemID, actionName: actionName, undoManager: undoManager)
        }
        undoManager?.setActionName(actionName)
    }

    func replaceLibrary(with newLibrary: FlameLibrary, actionName: String, undoManager: UndoManager?) {
        let before = library
        library = newLibrary
        for item in newLibrary.items where originalCameras[item.id] == nil {
            originalCameras[item.id] = CameraState(flame: item.flame)
        }
        pendingImpact = .fullRender
        revision += 1
        undoManager?.registerUndo(withTarget: self) { document in
            document.replaceLibrary(with: before, actionName: actionName, undoManager: undoManager)
        }
        undoManager?.setActionName(actionName)
    }

    @discardableResult
    func editLibrary<Result>(_ actionName: String, undoManager: UndoManager?, change: (inout FlameLibrary) -> Result) -> Result {
        var copy = library
        let result = change(&copy)
        replaceLibrary(with: copy, actionName: actionName, undoManager: undoManager)
        return result
    }

    func takePendingImpact() -> RenderImpact? {
        defer { pendingImpact = nil }
        return pendingImpact
    }
}
