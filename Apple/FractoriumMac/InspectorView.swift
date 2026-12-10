import FractoriumCore
import SwiftUI

enum InspectorTab: String, CaseIterable {
    case flame = "Flame"
    case transforms = "Transforms"
    case palette = "Palette"
}

struct InspectorPanel: View {
    @ObservedObject var document: FlameDocument
    let itemID: FlameItem.ID?
    @Binding var selectedXform: Int
    @Binding var affineKind: AffineKind

    @Environment(\.undoManager) private var undoManager
    @State private var tab: InspectorTab = .flame

    var body: some View {
        Group {
            if let itemID, let flame = document.flame(for: itemID) {
                VStack(spacing: 0) {
                    tabPicker
                    ScrollView {
                        content(flame: flame, itemID: itemID)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 12)
                    }
                }
            } else {
                ContentUnavailableView("No Flame Selected", systemImage: "sparkles")
            }
        }
        .frame(maxHeight: .infinity)
        .glassPanel()
    }

    private var tabPicker: some View {
        Picker("Inspector", selection: $tab) {
            ForEach(InspectorTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(10)
    }

    @ViewBuilder private func content(flame: Flame, itemID: FlameItem.ID) -> some View {
        switch tab {
        case .flame:
            FlameInspector(flame: flame, document: document, itemID: itemID, undoManager: undoManager)
        case .transforms:
            TransformsInspector(
                flame: flame,
                editing: { TransformEditing(document: document, itemID: itemID, index: $0, undoManager: undoManager) },
                selectedXform: $selectedXform,
                affineKind: $affineKind)
        case .palette:
            if let state = document.paletteState(for: itemID) {
                PaletteInspector(
                    state: state,
                    flame: flame,
                    curves: CurveEditingCallbacks(
                        live: { document.setFlameLive($0, for: itemID, impact: .accumOnly) },
                        commit: { document.commitFlame(from: $0, for: itemID, actionName: $1, impact: .accumOnly, undoManager: undoManager) },
                        replace: { document.replaceFlame(with: $0, for: itemID, actionName: $1, impact: .accumOnly, undoManager: undoManager) }),
                    onLive: { document.setPaletteLive($0, for: itemID) },
                    onCommit: { document.commitPalette(from: $0, for: itemID, actionName: $1, undoManager: undoManager) },
                    onReplace: { document.replacePalette(with: $0, for: itemID, actionName: $1, undoManager: undoManager) })
            }
        }
    }
}

struct FlameInspector: View {
    let flame: Flame
    let document: FlameDocument
    let itemID: FlameItem.ID
    let undoManager: UndoManager?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(flame.displayName).font(.headline).lineLimit(2)
                Text("\(flame.width) × \(flame.height) · \(flame.structureSummary)")
                    .font(.caption)
                    .foregroundStyle(DesignStyle.secondaryText)
            }
            .padding(.bottom, 6)
            BackgroundSection(style: flame.ink, editing: InkEditing(document: document, itemID: itemID, undoManager: undoManager))
            ForEach(ParameterGroup.flameGroups(inkMode: flame.ink.enabled)) { group in
                section(group)
            }
        }
    }

    private func section(_ group: ParameterGroup) -> some View {
        InspectorSection(title: group.title) {
            ForEach(group.specs) { spec in
                ParameterSlider(
                    spec: spec.slider,
                    value: flame[spec.parameter],
                    onLiveChange: { document.setLive(spec.parameter, to: $0, for: itemID) },
                    onCommit: { document.commit(spec.parameter, from: $0, to: $1, for: itemID, undoManager: undoManager) }
                )
            }
        }
    }
}
