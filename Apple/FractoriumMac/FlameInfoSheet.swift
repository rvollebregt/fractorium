import FractoriumCore
import SwiftUI

struct FlameInfo: Equatable {
    let name: String
    let size: String
    let transforms: String
    let variations: [String]
    let palette: String
    let usesXaos: Bool
    let quality: String

    init(flame: Flame) {
        name = flame.displayName
        size = "\(flame.width) × \(flame.height)"
        transforms = flame.structureSummary
        variations = Array(Set(flame.xforms.flatMap { $0.variations.map(\.name) })).sorted()
        palette = flame.palette.name.isEmpty ? "Embedded" : flame.palette.name
        usesXaos = flame.xforms.contains { $0.xaos.contains { $0 != 1 } }
        quality = "\(Int(flame[.quality])) · supersample \(Int(flame[.supersample]))"
    }
}

struct FlameInfoSheet: View {
    let info: FlameInfo
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(info.name).font(.title3.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                row("Size", info.size)
                row("Transforms", info.transforms)
                row("Xaos", info.usesXaos ? "Used" : "Not used")
                row("Palette", info.palette)
                row("Quality", info.quality)
                GridRow(alignment: .top) {
                    Text("Variations").foregroundStyle(.secondary)
                    Text(info.variations.joined(separator: ", ")).textSelection(.enabled)
                }
            }
            HStack {
                Spacer()
                Button("Done", action: onClose).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled)
        }
    }
}
