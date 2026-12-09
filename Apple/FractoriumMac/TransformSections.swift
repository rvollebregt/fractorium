import FractoriumCore
import SwiftUI

struct AffineSection: View {
    let affine: Affine
    @Binding var kind: AffineKind
    let editing: TransformEditing

    static let rotationStep = 15.0
    static let scaleStep = 1.1

    var body: some View {
        InspectorSection(title: "Affine", accessory: { kindPicker }) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                row("X", affine.a, affine.d, { $0.a = $1 }, { $0.d = $1 })
                row("Y", affine.b, affine.e, { $0.b = $1 }, { $0.e = $1 })
                row("O", affine.c, affine.f, { $0.c = $1 }, { $0.f = $1 })
            }
            quickActions
        }
    }

    private var kindPicker: some View {
        Picker("Affine", selection: $kind) {
            Text("Pre").tag(AffineKind.pre)
            Text("Post").tag(AffineKind.post)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 110)
    }

    private func row(_ label: String, _ first: Double, _ second: Double, _ setFirst: @escaping (inout Affine, Double) -> Void, _ setSecond: @escaping (inout Affine, Double) -> Void) -> some View {
        GridRow {
            Text(label).fontWeight(.semibold).foregroundStyle(DesignStyle.secondaryText).frame(width: 18)
            NumberField(label: "\(label) first", value: first, fractionDigits: 4) { value in update { setFirst(&$0, value) } }
            NumberField(label: "\(label) second", value: second, fractionDigits: 4) { value in update { setSecond(&$0, value) } }
        }
    }

    private var quickActions: some View {
        HStack(spacing: 4) {
            action("arrow.counterclockwise", "Rotate counterclockwise", .rotate(degrees: -Self.rotationStep))
            action("arrow.clockwise", "Rotate clockwise", .rotate(degrees: Self.rotationStep))
            action("minus.magnifyingglass", "Scale down", .scale(1 / Self.scaleStep))
            action("plus.magnifyingglass", "Scale up", .scale(Self.scaleStep))
            action("arrow.left.and.right.righttriangle.left.righttriangle.right", "Flip horizontally", .flipHorizontal)
            action("arrow.up.and.down.righttriangle.up.righttriangle.down", "Flip vertically", .flipVertical)
            Button("Reset") { apply(.reset, name: "Reset Affine") }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
        .padding(.top, 4)
    }

    private func action(_ symbol: String, _ name: String, _ operation: AffineOperation) -> some View {
        Button { apply(operation, name: name) } label: { Image(systemName: symbol).frame(maxWidth: .infinity) }
            .buttonStyle(.glass)
            .controlSize(.small)
            .help(name)
            .accessibilityLabel(name)
    }

    private func apply(_ operation: AffineOperation, name: String) {
        update(name: name) { $0 = operation.applied(to: $0) }
    }

    private func update(name: String = "Edit Affine", _ change: (inout Affine) -> Void) {
        var updated = affine
        change(&updated)
        editing.edit(name) { $0.setAffine(updated, kind: kind, xform: editing.index) }
    }
}

struct VariationsSection: View {
    let variations: [VariationInstance]
    let editing: TransformEditing

    @State private var search = ""
    @State private var kind: VariationKind = .normal
    @State private var showsCatalog = false

    var body: some View {
        InspectorSection(title: "Variations") {
            addField
            ForEach(variations) { variation in
                VariationRow(variation: variation, editing: editing)
            }
        }
    }

    private var addField: some View {
        HStack(spacing: 6) {
            SearchField(text: $search, prompt: "Add variation…")
                .onChange(of: search) { showsCatalog = !search.isEmpty }
                .popover(isPresented: $showsCatalog, arrowEdge: .leading) { catalogList }
            Picker("Kind", selection: $kind) {
                ForEach(VariationKind.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            .labelsHidden()
            .frame(width: 92)
        }
    }

    private var catalogList: some View {
        let matches = VariationCatalog.all().filter { $0.name.localizedCaseInsensitiveContains(search) }.prefix(40)
        return List(Array(matches)) { entry in
            Button { add(entry.name) } label: {
                HStack {
                    Text(entry.name)
                    Spacer()
                    Text(entry.parameterCount == 0 ? "" : "\(entry.parameterCount) parameters").foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("catalog-\(entry.name)")
        }
        .frame(width: 280, height: 320)
    }

    private func add(_ name: String) {
        editing.edit("Add \(name)") { _ = $0.addVariation(name, kind: kind, xform: editing.index) }
        search = ""
        showsCatalog = false
    }
}

struct VariationRow: View {
    let variation: VariationInstance
    let editing: TransformEditing

    var body: some View {
        DisclosureGroup {
            ForEach(variation.parameters) { parameter in
                HStack {
                    Text(parameter.name).foregroundStyle(DesignStyle.secondaryText).lineLimit(1)
                    Spacer()
                    NumberField(label: parameter.name, value: parameter.value, fractionDigits: 4, width: 80) { value in
                        editing.edit(variation.name) { $0.setVariationParameter(parameter.name, to: value, name: variation.name, kind: variation.kind, xform: editing.index) }
                    }
                }
            }
        } label: {
            header
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            Text(variation.name).fontWeight(.medium).lineLimit(1)
            if variation.kind != .normal {
                Text(variation.kind.rawValue)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(variation.kind == .pre ? Color.blue.opacity(0.25) : Color.orange.opacity(0.25), in: .rect(cornerRadius: 4))
            }
            Spacer()
            NumberField(label: "\(variation.name) weight", value: variation.weight, fractionDigits: 4, width: 70) { value in
                editing.edit("\(variation.name) Weight") { $0.setVariationWeight(value, name: variation.name, kind: variation.kind, xform: editing.index) }
            }
            Button { editing.edit("Remove \(variation.name)") { _ = $0.removeVariation(variation.name, kind: variation.kind, xform: editing.index) } } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Remove \(variation.name)")
        }
    }
}

struct XaosSection: View {
    let xforms: [Xform]
    let editing: TransformEditing

    var body: some View {
        let regular = xforms.filter { !$0.isFinal }
        InspectorSection(title: "Xaos") {
            Text("Weight of each transform following transform \(editing.index + 1)")
                .font(.caption)
                .foregroundStyle(DesignStyle.secondaryText)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Array(regular[editing.index].xaos.enumerated()), id: \.offset) { target, value in
                    GridRow {
                        Text("→ \(target + 1)").foregroundStyle(DesignStyle.secondaryText).gridColumnAlignment(.leading)
                        NumberField(label: "Xaos to \(target + 1)", value: value, fractionDigits: 3) { newValue in
                            editing.edit("Xaos") { $0.setXaos(from: editing.index, to: target, value: newValue) }
                        }
                    }
                }
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        for (subview, origin) in zip(subviews, rows.origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (origins: [CGPoint], width: CGFloat, height: CGFloat) {
        var origins: [CGPoint] = []
        var cursor = CGPoint.zero
        var rowHeight: CGFloat = 0
        var maxWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if cursor.x > 0 && cursor.x + size.width > width {
                cursor = CGPoint(x: 0, y: cursor.y + rowHeight + spacing)
                rowHeight = 0
            }
            origins.append(cursor)
            cursor.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxWidth = max(maxWidth, cursor.x)
        }
        return (origins, maxWidth, cursor.y + rowHeight)
    }
}
