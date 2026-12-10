import AppKit
import FractoriumCore
import SwiftUI

@MainActor
enum TransformClipboard {
    static var content: (flame: Flame, index: Int)?
}

@MainActor
struct DocumentActions {
    let document: FlameDocument
    let selection: Binding<FlameItem.ID?>
    let selectedXform: Int
    let undoManager: UndoManager?
    let showRender: () -> Void
    let showInfo: () -> Void
    let togglePanel: (Panel) -> Void

    enum Panel { case library, inspector, guides }

    private var selectedID: FlameItem.ID? { selection.wrappedValue }
    var selectedFlame: Flame? { selectedID.flatMap(document.flame(for:)) }
    var hasSelection: Bool { selectedFlame != nil }

    func newRandomFlame() {
        append([AppSettings.newRandomFlame()], actionName: "New Random Flame")
    }

    func duplicateFlame() {
        guard let id = selectedID else { return }
        selection.wrappedValue = document.editLibrary("Duplicate Flame", undoManager: undoManager) { $0.duplicate(id) } ?? id
    }

    func deleteFlame() {
        guard let id = selectedID, let index = document.library.items.firstIndex(where: { $0.id == id }) else { return }
        guard document.library.items.count > 1 else { return NSSound.beep() }
        document.editLibrary("Delete Flame", undoManager: undoManager) { _ = $0.remove(id) }
        let items = document.library.items
        selection.wrappedValue = items[min(index, items.count - 1)].id
    }

    func renameFlame(_ id: FlameItem.ID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        document.editLibrary("Rename Flame", undoManager: undoManager) { _ = $0.rename(id, to: trimmed) }
    }

    func copyFlameXML() {
        guard let flame = selectedFlame else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(FlameFileIO.xml(for: [flame]), forType: .string)
    }

    func pasteFlames() {
        guard let xml = NSPasteboard.general.string(forType: .string), let flames = try? FlameFileIO.load(xml: xml) else {
            return NSSound.beep()
        }
        append(flames, actionName: "Paste Flames")
    }

    func copyTransform() {
        guard let flame = selectedFlame, flame.xforms.indices.contains(selectedXform) else { return }
        TransformClipboard.content = (flame, selectedXform)
    }

    func pasteTransform() {
        guard let id = selectedID, let clip = TransformClipboard.content else { return NSSound.beep() }
        document.edit(id, actionName: "Paste Transform", undoManager: undoManager) { _ = $0.appendXform(from: clip.flame, index: clip.index) }
    }

    func mutate(_ mode: MutationMode) {
        editSelected("Mutate \(mode.label)") { $0 = FlameTools.mutated($0, mode: mode) }
    }

    func addSymmetry(_ kind: SymmetryKind) {
        editSelected("Add \(kind.label)") { $0.addSymmetry(kind) }
    }

    func flatten() { editSelected("Flatten") { $0.flatten() } }
    func unflatten() { editSelected("Unflatten") { $0.unflatten() } }

    func crossWithNext(_ mode: CrossMode) {
        let items = document.library.items
        guard let id = selectedID, let index = items.firstIndex(where: { $0.id == id }), items.count > 1 else { return NSSound.beep() }
        var child = FlameTools.crossed(items[index].flame, items[(index + 1) % items.count].flame, mode: mode)
        child.name = "\(items[index].flame.name) × \(items[(index + 1) % items.count].flame.name)"
        append([child], actionName: "Cross Flames")
    }

    func rotationSequence(frames: Int) {
        guard let flame = selectedFlame else { return }
        append(FlameTools.rotationSequence(flame, frames: frames), actionName: "Rotation Sequence")
    }

    func importFiles(_ urls: [URL], actionName: String = "Import Flames") {
        let flames = urls.flatMap { (try? FlameFileIO.load(from: $0)) ?? [] }
        guard !flames.isEmpty else { return NSSound.beep() }
        append(flames, actionName: actionName)
    }

    func openExample(_ example: ExampleFile) {
        importFiles([example.url], actionName: "Open \(example.title)")
    }

    func importWithPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.flame, .xml]
        if panel.runModal() == .OK { importFiles(panel.urls) }
    }

    private func editSelected(_ actionName: String, change: (inout Flame) -> Void) {
        guard let id = selectedID else { return }
        document.edit(id, actionName: actionName, undoManager: undoManager, change: change)
    }

    private func append(_ flames: [Flame], actionName: String) {
        let anchor = selectedID
        let ids = document.editLibrary(actionName, undoManager: undoManager) { library in
            var last = anchor
            return flames.map { flame -> FlameItem.ID in
                last = library.insert(flame, after: last)
                return last!
            }
        }
        if let first = ids.first { selection.wrappedValue = first }
    }
}

struct FlameActionsKey: FocusedValueKey {
    typealias Value = DocumentActions
}

extension FocusedValues {
    var flameActions: DocumentActions? {
        get { self[FlameActionsKey.self] }
        set { self[FlameActionsKey.self] = newValue }
    }
}

struct FractoriumCommands: Commands {
    @FocusedValue(\.flameActions) private var actions

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Menu("Open Example") {
                ForEach(ExampleLibrary.files()) { example in Button(example.title) { openExample(example) } }
            }
            Divider()
            Button("New Random Flame") { actions?.newRandomFlame() }.keyboardShortcut("n", modifiers: [.command, .shift])
            Button("Duplicate Flame") { actions?.duplicateFlame() }.keyboardShortcut("d", modifiers: .command)
            Button("Delete Flame") { actions?.deleteFlame() }
            Button("Import Flames…") { actions?.importWithPanel() }
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Copy Flame XML") { actions?.copyFlameXML() }.keyboardShortcut("c", modifiers: [.command, .option])
            Button("Paste Flames") { actions?.pasteFlames() }.keyboardShortcut("v", modifiers: [.command, .option])
            Button("Copy Transform") { actions?.copyTransform() }
            Button("Paste Transform") { actions?.pasteTransform() }
        }
        CommandGroup(before: .sidebar) {
            Button("Show or Hide Library") { actions?.togglePanel(.library) }.keyboardShortcut("s", modifiers: [.command, .control])
            Button("Show or Hide Inspector") { actions?.togglePanel(.inspector) }.keyboardShortcut("i", modifiers: [.command, .option])
            Button("Show or Hide Guides") { actions?.togglePanel(.guides) }.keyboardShortcut("g", modifiers: [.command, .option])
            Divider()
        }
        CommandMenu("Flame") { flameMenu }
    }

    private func openExample(_ example: ExampleFile) {
        if let actions {
            actions.openExample(example)
        } else {
            ExampleLibrary.open(example)
        }
    }

    @ViewBuilder private var flameMenu: some View {
        Menu("Mutate") { ForEach(MutationMode.allCases, id: \.self) { mode in Button(mode.label) { actions?.mutate(mode) } } }
        Menu("Cross with Next Flame") { ForEach(CrossMode.allCases, id: \.self) { mode in Button(mode.label) { actions?.crossWithNext(mode) } } }
        Menu("Add Symmetry") { ForEach(SymmetryKind.allCases, id: \.self) { kind in Button(kind.label) { actions?.addSymmetry(kind) } } }
        Divider()
        Button("Flatten") { actions?.flatten() }
        Button("Unflatten") { actions?.unflatten() }
        Divider()
        Menu("Generate Rotation Sequence") { ForEach([12, 24, 60], id: \.self) { count in Button("\(count) Frames") { actions?.rotationSequence(frames: count) } } }
        Divider()
        Button("Render…") { actions?.showRender() }.keyboardShortcut("r", modifiers: .command)
        Button("Flame Info") { actions?.showInfo() }.keyboardShortcut("i", modifiers: .command)
    }
}
