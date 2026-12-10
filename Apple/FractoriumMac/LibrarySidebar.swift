import AppKit
import FractoriumCore
import SwiftUI

struct LibraryPanel: View {
    let fileName: String
    let items: [FlameItem]
    @Binding var selection: FlameItem.ID?
    let thumbnails: ThumbnailStore
    let actions: DocumentActions

    @State private var search = ""
    @State private var renaming: FlameItem.ID?
    @State private var newName = ""

    var body: some View {
        VStack(spacing: 10) {
            SearchField(text: $search, prompt: "Search flames")
            header
            List(filteredItems, selection: $selection) { item in
                FlameRow(item: item, thumbnail: thumbnails.images[item.id])
                    .task(id: item.flame.xml.hashValue) { await thumbnails.request(item) }
                    .contextMenu { rowMenu(for: item) }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .accessibilityIdentifier("library")
            .dropDestination(for: URL.self) { urls, _ in
                actions.importFiles(urls)
                return true
            }
            bottomButtons
        }
        .padding(10)
        .glassPanel()
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(fileName).fontWeight(.semibold).lineLimit(1)
            Spacer()
            Text(items.count == 1 ? "1 flame" : "\(items.count) flames")
        }
        .font(.caption)
        .foregroundStyle(DesignStyle.secondaryText)
        .padding(.horizontal, 4)
    }

    private var bottomButtons: some View {
        HStack(spacing: 6) {
            Button { actions.newRandomFlame() } label: { Text("New Flame").frame(maxWidth: .infinity) }
            Button { NSDocumentController.shared.openDocument(nil) } label: { Text("Open…").frame(maxWidth: .infinity) }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .alert("Rename Flame", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") { if let id = renaming { actions.renameFlame(id, to: newName) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder private func rowMenu(for item: FlameItem) -> some View {
        Button("Duplicate") { selection = item.id; actions.duplicateFlame() }
        Button("Rename…") { newName = item.flame.name; renaming = item.id }
        Divider()
        Button("Delete", role: .destructive) { selection = item.id; actions.deleteFlame() }
            .disabled(items.count <= 1)
    }

    private var filteredItems: [FlameItem] {
        guard !search.isEmpty else { return items }
        return items.filter { $0.flame.displayName.localizedCaseInsensitiveContains(search) }
    }
}

struct SearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .accessibilityIdentifier(prompt)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(DesignStyle.fieldBackground, in: .rect(cornerRadius: 8))
    }
}

struct FlameRow: View {
    let item: FlameItem
    let thumbnail: CGImage?

    var body: some View {
        HStack(spacing: 9) {
            thumbnailView
                .frame(width: 46, height: 30)
                .clipShape(.rect(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.flame.displayName).lineLimit(1)
                Text(item.flame.structureSummary)
                    .font(.caption)
                    .foregroundStyle(DesignStyle.secondaryText)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var thumbnailView: some View {
        if let thumbnail {
            Image(decorative: thumbnail, scale: 1).resizable().aspectRatio(contentMode: .fill)
        } else {
            Rectangle().fill(.black)
        }
    }
}
