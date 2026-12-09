import FractoriumCore
import SwiftUI

struct TransformEditing {
    let document: FlameDocument
    let itemID: FlameItem.ID
    let index: Int
    let undoManager: UndoManager?

    func edit(_ actionName: String, _ change: (inout Flame) -> Void) {
        document.edit(itemID, actionName: actionName, undoManager: undoManager, change: change)
    }

    func live(_ change: (inout Flame) -> Void) {
        guard var flame = document.flame(for: itemID) else { return }
        change(&flame)
        document.setFlameLive(flame, for: itemID)
    }

    func commit(_ actionName: String, restoring change: (inout Flame) -> Void) {
        guard var before = document.flame(for: itemID) else { return }
        change(&before)
        document.commitFlame(from: before, for: itemID, actionName: actionName, undoManager: undoManager)
    }
}

struct TransformsInspector: View {
    let flame: Flame
    let editing: (Int) -> TransformEditing
    @Binding var selectedXform: Int
    @Binding var affineKind: AffineKind

    var body: some View {
        let xforms = flame.xforms
        let index = min(selectedXform, max(xforms.count - 1, 0))
        VStack(alignment: .leading, spacing: 0) {
            XformChipBar(xforms: xforms, palette: flame.palette, selected: $selectedXform, editing: editing(index))
            if xforms.indices.contains(index) {
                let xform = xforms[index]
                XformSettingsSection(xform: xform, editing: editing(index))
                AffineSection(affine: xform.affine(affineKind), kind: $affineKind, editing: editing(index))
                VariationsSection(variations: xform.variations, editing: editing(index))
                if !xform.isFinal {
                    XaosSection(xforms: xforms, editing: editing(index))
                }
            }
        }
    }
}

struct InspectorSection<Content: View, Accessory: View>: View {
    let title: String
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                accessory
            }
            content
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(DesignStyle.hairline).frame(height: 1) }
    }
}

extension InspectorSection where Accessory == EmptyView {
    init(title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}

struct XformChipBar: View {
    let xforms: [Xform]
    let palette: Palette
    @Binding var selected: Int
    let editing: TransformEditing

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(xforms.enumerated()), id: \.offset) { index, xform in
                chip(index: index, xform: xform)
            }
            addMenu
        }
        .padding(.vertical, 10)
    }

    private func chip(index: Int, xform: Xform) -> some View {
        let isSelected = index == selected
        return Button { selected = index } label: {
            HStack(spacing: 6) {
                Circle().fill(Color(paletteColor: palette.color(at: xform.colorIndex))).frame(width: 9, height: 9)
                Text(xform.isFinal ? "Final" : "\(index + 1)")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(isSelected ? Color.accentColor.opacity(0.35) : Color.white.opacity(0.06), in: .capsule)
            .overlay(Capsule().strokeBorder(isSelected ? Color.accentColor : Color.white.opacity(0.12)))
            .contentShape(.capsule)
        }
            .buttonStyle(.plain)
            .accessibilityLabel(xform.isFinal ? "Final transform" : "Transform \(index + 1)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .contextMenu { chipMenu(index: index, xform: xform) }
    }

    @ViewBuilder private func chipMenu(index: Int, xform: Xform) -> some View {
        if !xform.isFinal {
            Button("Duplicate") { editing.edit("Duplicate Transform") { selected = $0.duplicateXform(index) ?? selected } }
        }
        Button("Delete", role: .destructive) {
            editing.edit("Delete Transform") { _ = $0.deleteXform(index) }
            selected = max(0, min(selected, xforms.count - 2))
        }
        .disabled(!xform.isFinal && xforms.filter { !$0.isFinal }.count <= 1)
    }

    private var addMenu: some View {
        Menu {
            Button("Add Transform") { editing.edit("Add Transform") { selected = $0.addXform() } }
            Button("Add Final Transform") { editing.edit("Add Final Transform") { _ = $0.addFinalXform(); selected = $0.xformCount } }
                .disabled(xforms.contains(where: \.isFinal))
        } label: {
            Image(systemName: "plus")
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3])))
                .contentShape(.capsule)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("Add transform")
    }
}

struct XformSettingsSection: View {
    let xform: Xform
    let editing: TransformEditing

    var body: some View {
        InspectorSection(title: xform.isFinal ? "Final transform" : "Transform \(editing.index + 1)") {
            ForEach(fields, id: \.self) { field in
                ParameterSlider(
                    spec: field.slider,
                    value: xform.value(of: field),
                    onLiveChange: { value in editing.live { $0.set(field, to: value, xform: editing.index) } },
                    onCommit: { from, to in
                        editing.live { $0.set(field, to: to, xform: editing.index) }
                        guard from != to else { return }
                        editing.commit(field.slider.label) { $0.set(field, to: from, xform: editing.index) }
                    }
                )
            }
        }
    }

    private var fields: [XformField] {
        xform.isFinal ? XformField.allCases.filter { $0 != .weight } : XformField.allCases
    }
}
