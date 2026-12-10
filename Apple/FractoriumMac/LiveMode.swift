import AppKit
import FractoriumCore
import FractoriumMCPKit
import Observation

@MainActor
final class LiveDocuments {
    struct Entry {
        let id: String
        weak var document: FlameDocument?
        weak var undoManager: UndoManager?
        var url: URL?
    }

    static let shared = LiveDocuments()

    private(set) var entries: [Entry] = []
    private var nextNumber = 1

    var ids: [String] {
        purge()
        return entries.map(\.id)
    }

    @discardableResult
    func register(_ document: FlameDocument, undoManager: UndoManager?, url: URL?) -> String {
        purge()
        if let index = entries.firstIndex(where: { $0.document === document }) {
            entries[index].undoManager = undoManager
            entries[index].url = url
            return entries[index].id
        }
        let entry = Entry(id: "doc\(nextNumber)", document: document, undoManager: undoManager, url: url)
        nextNumber += 1
        entries.append(entry)
        return entry.id
    }

    func unregister(_ document: FlameDocument) {
        entries.removeAll { $0.document === document || $0.document == nil }
    }

    func entry(_ id: String) -> Entry? {
        purge()
        return entries.first { $0.id == id }
    }

    private func purge() {
        entries.removeAll { $0.document == nil }
    }
}

@MainActor
@Observable
final class LiveActivity {
    static let shared = LiveActivity()
    static let connectedInterval: TimeInterval = 120

    private(set) var lastCall: Date?

    func record() {
        lastCall = Date()
    }

    func isConnected(at date: Date) -> Bool {
        guard let lastCall else { return false }
        return date.timeIntervalSince(lastCall) < Self.connectedInterval
    }
}

final class LiveStore: FlameStore, @unchecked Sendable {
    let rendererKind: FlameRenderer.Kind
    let modeDescription = "live (editing the documents open in Fractorium; every change can be undone there)"
    private let previews: PreviewRendering
    @MainActor private var actionName = "Claude"

    init(rendererKind: FlameRenderer.Kind) {
        self.rendererKind = rendererKind
        previews = PreviewRendering(kind: rendererKind)
    }

    func willRun(tool: String) async {
        await MainActor.run {
            actionName = "Claude: \(tool)"
            LiveActivity.shared.record()
        }
    }

    func documentIDs() async -> [String] {
        await MainActor.run { LiveDocuments.shared.ids }
    }

    func document(_ id: String) async throws -> SessionDocument {
        try await MainActor.run {
            let (entry, document) = try resolve(id)
            return SessionDocument(library: document.library, url: entry.url)
        }
    }

    func update(_ id: String, _ index: Int, _ change: @escaping @Sendable (inout Flame) throws -> Void) async throws -> Flame {
        try await MainActor.run {
            let (entry, document) = try resolve(id)
            let items = document.library.items
            guard items.indices.contains(index) else { throw ToolError.unknownFlame(index, count: items.count) }
            var flame = items[index].flame
            try change(&flame)
            document.replaceFlame(with: flame, for: items[index].id, actionName: actionName, undoManager: entry.undoManager)
            return flame
        }
    }

    func append(_ flames: [Flame], to id: String) async throws -> Range<Int> {
        try await MainActor.run {
            let (entry, document) = try resolve(id)
            let start = document.library.items.count
            document.editLibrary(actionName, undoManager: entry.undoManager) { $0.items += flames.map { FlameItem(flame: $0) } }
            return start..<document.library.items.count
        }
    }

    func open(_ url: URL) async throws -> String {
        if let existing = await MainActor.run(body: { LiveDocuments.shared.entries.first { $0.url?.standardizedFileURL == url.standardizedFileURL }?.id }) {
            return existing
        }
        await MainActor.run { NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in } }
        return try await waitForEntry { $0.url?.standardizedFileURL == url.standardizedFileURL }
    }

    func create(_ library: FlameLibrary) async throws -> String {
        let existing = Set(await documentIDs())
        await MainActor.run { _ = try? NSDocumentController.shared.openUntitledDocumentAndDisplay(true) }
        let id = try await waitForEntry { !existing.contains($0.id) }
        try await MainActor.run {
            let (entry, document) = try resolve(id)
            document.replaceLibrary(with: library, actionName: actionName, undoManager: entry.undoManager)
        }
        return id
    }

    func save(_ id: String, to url: URL?) async throws -> URL {
        try await MainActor.run {
            let (entry, document) = try resolve(id)
            if let url, url.standardizedFileURL != entry.url?.standardizedFileURL {
                try document.library.data().write(to: url)
                return url
            }
            guard let fileURL = entry.url, let nsDocument = NSDocumentController.shared.document(for: fileURL) else {
                throw ToolError.missingArgument("path")
            }
            nsDocument.save(nil)
            return fileURL
        }
    }

    func preview(_ flame: Flame, maxSize: Int, quality: Double?) async throws -> RenderedImage {
        try previews.render(flame, maxSize: maxSize, quality: quality)
    }

    @MainActor private func resolve(_ id: String) throws -> (LiveDocuments.Entry, FlameDocument) {
        guard let entry = LiveDocuments.shared.entry(id), let document = entry.document else { throw ToolError.unknownDocument(id) }
        return (entry, document)
    }

    private func waitForEntry(timeout: Duration = .seconds(10), _ matches: @escaping @MainActor (LiveDocuments.Entry) -> Bool) async throws -> String {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if let id = await MainActor.run(body: { LiveDocuments.shared.entries.first(where: matches)?.id }) { return id }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw ToolError.operationFailed("The document did not open in Fractorium in time.")
    }
}

@MainActor
final class LiveBridge {
    static let shared = LiveBridge()
    static let enabledKey = "liveModeEnabled"
    static let socketOverrideKey = "FractoriumLiveSocket"

    private var server: UnixSocketServer?
    let store = LiveStore(rendererKind: AppSettings.preferredRenderer)

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    static var socketPath: String {
        UserDefaults.standard.string(forKey: socketOverrideKey) ?? LiveSocket.defaultPath
    }

    var isRunning: Bool { server != nil }

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func start(path: String = LiveBridge.socketPath) {
        guard server == nil, !UnixSocket.isListening(path: path) else { return }
        let dispatcher = ToolDispatcher(session: store)
        server = try? UnixSocketServer(path: path, handler: LiveServerHandler.handler(for: dispatcher))
    }

    func stop() {
        server?.stop()
        server = nil
    }

    func applySetting() {
        if Self.isEnabled && !Self.isRunningTests { start() } else { stop() }
    }
}
