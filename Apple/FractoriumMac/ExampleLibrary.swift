import AppKit

struct ExampleFile: Identifiable, Hashable {
    let url: URL

    var id: URL { url }

    var title: String {
        url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ").capitalizedFirstLetter
    }
}

enum ExampleLibrary {
    static let folderName = "examples"

    static func files(in bundle: Bundle = .main) -> [ExampleFile] {
        guard let folder = bundle.resourceURL?.appending(path: folderName),
              let urls = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return urls.filter { $0.pathExtension == "flame" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map(ExampleFile.init)
    }

    @MainActor
    static func open(_ example: ExampleFile) {
        do {
            _ = try NSDocumentController.shared.duplicateDocument(withContentsOf: example.url, copying: true, displayName: example.title)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

private extension String {
    var capitalizedFirstLetter: String {
        prefix(1).uppercased() + dropFirst()
    }
}
