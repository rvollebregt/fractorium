import FractoriumCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var document: FlameDocument
    let fileName: String
    var fileURL: URL? = nil

    @Environment(\.undoManager) private var undoManager
    @State private var selection: FlameItem.ID?
    @State private var preview = PreviewModel()
    @State private var thumbnails = ThumbnailStore()
    @State private var showsLibrary = true
    @State private var showsInspector = true
    @State private var showsGuides = true
    @State private var selectedXform = 0
    @State private var affineKind: AffineKind = .pre
    @State private var finalRender: FinalRenderModel?
    @State private var info: FlameInfo?

    var body: some View {
        panels
            .padding(DesignStyle.panelSpacing)
            .background { BackdropView(image: backdropImage) }
            .animation(.snappy, value: showsLibrary)
            .animation(.snappy, value: showsInspector)
            .navigationSubtitle(selectedItem?.flame.displayName ?? "")
            .toolbar { toolbarContent }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .preferredColorScheme(.dark)
            .focusedSceneValue(\.flameActions, actions)
            .onAppear {
                selectFirstFlame()
                LiveDocuments.shared.register(document, undoManager: undoManager, url: fileURL)
            }
            .onDisappear { LiveDocuments.shared.unregister(document) }
            .onChange(of: fileURL) { LiveDocuments.shared.register(document, undoManager: undoManager, url: fileURL) }
            .sheet(isPresented: isPresenting($finalRender)) { renderSheet }
            .sheet(isPresented: isPresenting($info)) { infoSheet }
            .onChange(of: selection) {
                selectedXform = 0
                showSelectedFlame(impact: .fullRender)
            }
            .onChange(of: document.revision) { refreshAfterEdit() }
    }

    private var actions: DocumentActions {
        DocumentActions(
            document: document, selection: $selection, selectedXform: selectedXform, undoManager: undoManager,
            showRender: openRenderSheet, showInfo: openInfo, togglePanel: toggle)
    }

    private var panels: some View {
        HStack(spacing: DesignStyle.panelSpacing) {
            if showsLibrary {
                LibraryPanel(fileName: fileName, items: document.library.items, selection: $selection, thumbnails: thumbnails, actions: actions)
                    .frame(width: 260)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            canvas
            if showsInspector {
                InspectorPanel(document: document, itemID: selection, selectedXform: $selectedXform, affineKind: $affineKind)
                    .frame(width: 340)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    private var canvas: some View {
        CanvasView(
            preview: preview,
            flame: selectedItem?.flame,
            originalCamera: selection.flatMap { document.originalCameras[$0] },
            guides: guidesState,
            onCameraLive: { camera in
                if let id = selection { document.setCameraLive(camera, for: id) }
            },
            onCameraCommit: { start, end in
                if let id = selection { document.commitCamera(from: start, to: end, for: id, undoManager: undoManager) }
            }
        )
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            PanelToggle(title: "Library", systemImage: "sidebar.leading", isShown: $showsLibrary, shortcutLabel: "⌃⌘S")
        }
        ToolbarItem(placement: .primaryAction) {
            Toggle(isOn: $showsGuides) { Label("Guides", systemImage: "triangle") }
                .help(showsGuides ? "Hide transform guides (⌥⌘G)" : "Show transform guides (⌥⌘G)")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { undoManager?.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .help("Undo (⌘Z)")
                .disabled(!(undoManager?.canUndo ?? false))
            Button { undoManager?.redo() } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                .help("Redo (⇧⌘Z)")
                .disabled(!(undoManager?.canRedo ?? false))
        }
        ToolbarItem(placement: .primaryAction) {
            Button { actions.newRandomFlame() } label: { Label("Random", systemImage: "dice") }
                .help("New random flame (⇧⌘N)")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Render…", action: openRenderSheet)
                .buttonStyle(.borderedProminent)
                .help("Render the selected flame to an image (⌘R)")
                .disabled(selectedItem == nil)
        }
        ToolbarItem(placement: .primaryAction) {
            PanelToggle(title: "Inspector", systemImage: "sidebar.trailing", isShown: $showsInspector, shortcutLabel: "⌥⌘I")
        }
    }

    @ViewBuilder private var renderSheet: some View {
        if let finalRender {
            FinalRenderSheet(model: finalRender) { self.finalRender = nil }
        }
    }

    @ViewBuilder private var infoSheet: some View {
        if let info {
            FlameInfoSheet(info: info) { self.info = nil }
        }
    }

    private func isPresenting<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private var guidesState: GuidesState? {
        guard showsGuides, let id = selection, let flame = selectedItem?.flame else { return nil }
        let editing = TransformEditing(document: document, itemID: id, index: selectedXform, undoManager: undoManager)
        return GuidesState(xforms: flame.xforms, selected: selectedXform, kind: affineKind, editing: editing)
    }

    private var selectedItem: FlameItem? {
        document.library.item(withID: selection)
    }

    private var backdropImage: CGImage? {
        selection.flatMap { thumbnails.images[$0] } ?? preview.image
    }

    private func openRenderSheet() {
        guard let flame = selectedItem?.flame else { return }
        finalRender = FinalRenderModel(selected: flame, allFlames: document.library.items.map(\.flame))
    }

    private func openInfo() {
        info = selectedItem.map { FlameInfo(flame: $0.flame) }
    }

    private func toggle(_ panel: DocumentActions.Panel) {
        switch panel {
        case .library: showsLibrary.toggle()
        case .inspector: showsInspector.toggle()
        case .guides: showsGuides.toggle()
        }
    }

    private func selectFirstFlame() {
        if selection == nil {
            selection = document.library.items.first?.id
        }
        showSelectedFlame(impact: .fullRender)
    }

    private func refreshAfterEdit() {
        if selectedItem == nil {
            selection = document.library.items.first?.id
        }
        showSelectedFlame(impact: document.takePendingImpact() ?? .fullRender)
    }

    private func showSelectedFlame(impact: RenderImpact) {
        if let item = selectedItem {
            preview.show(item.flame, impact: impact)
        }
    }
}

struct PanelToggle: View {
    let title: String
    let systemImage: String
    @Binding var isShown: Bool
    let shortcutLabel: String

    var body: some View {
        Button {
            isShown.toggle()
        } label: {
            Label(title, systemImage: systemImage)
        }
        .help("\(isShown ? "Hide" : "Show") \(title) (\(shortcutLabel))")
    }
}
