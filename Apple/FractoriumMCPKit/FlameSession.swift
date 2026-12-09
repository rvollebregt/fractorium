import Foundation
import FractoriumCore

public struct SessionDocument: Sendable {
    public var library: FlameLibrary
    public var url: URL?

    public init(library: FlameLibrary, url: URL?) {
        self.library = library
        self.url = url
    }
}

public enum ToolError: Error, Equatable, CustomStringConvertible {
    case missingArgument(String)
    case invalidArgument(String, String)
    case unknownDocument(String)
    case unknownFlame(Int, count: Int)
    case operationFailed(String)

    public var description: String {
        switch self {
        case .missingArgument(let name): "Missing required argument '\(name)'."
        case .invalidArgument(let name, let reason): "Invalid argument '\(name)': \(reason)"
        case .unknownDocument(let id): "No open document '\(id)'. Use open_file or new_document first."
        case .unknownFlame(let index, let count): "Flame \(index) does not exist; the document has \(count) flames (0–\(max(count - 1, 0)))."
        case .operationFailed(let reason): reason
        }
    }
}

public protocol FlameStore: Sendable {
    var rendererKind: FlameRenderer.Kind { get }
    var modeDescription: String { get }
    func willRun(tool: String) async
    func documentIDs() async -> [String]
    func document(_ id: String) async throws -> SessionDocument
    func update(_ id: String, _ index: Int, _ change: @escaping @Sendable (inout Flame) throws -> Void) async throws -> Flame
    func append(_ flames: [Flame], to id: String) async throws -> Range<Int>
    func open(_ url: URL) async throws -> String
    func create(_ library: FlameLibrary) async throws -> String
    func save(_ id: String, to url: URL?) async throws -> URL
    func preview(_ flame: Flame, maxSize: Int, quality: Double?) async throws -> RenderedImage
}

extension FlameStore {
    public func flame(_ id: String, _ index: Int) async throws -> Flame {
        let items = try await document(id).library.items
        guard items.indices.contains(index) else { throw ToolError.unknownFlame(index, count: items.count) }
        return items[index].flame
    }
}

public final class PreviewRendering: @unchecked Sendable {
    private let lock = NSLock()
    private let kind: FlameRenderer.Kind
    private var renderer: FlameRenderer?

    public init(kind: FlameRenderer.Kind) {
        self.kind = kind
    }

    public func render(_ flame: Flame, maxSize: Int, quality: Double?) throws -> RenderedImage {
        var small = flame.fitted(within: maxSize)
        small[.quality] = quality ?? min(flame[.quality], 150)
        small[.supersample] = 1
        return try lock.withLock {
            if renderer == nil { renderer = try FlameRenderer(kind: kind) }
            return try renderer!.render(small)
        }
    }
}

public actor FlameSession: FlameStore {
    private var documents: [String: SessionDocument] = [:]
    private var nextNumber = 1
    private let previews: PreviewRendering
    public nonisolated let rendererKind: FlameRenderer.Kind
    public nonisolated let modeDescription = "standalone (documents held by fractorium-mcp)"

    public init(rendererKind: FlameRenderer.Kind) {
        self.rendererKind = rendererKind
        previews = PreviewRendering(kind: rendererKind)
    }

    public func willRun(tool: String) async {}

    public func documentIDs() -> [String] {
        documents.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public func document(_ id: String) throws -> SessionDocument {
        guard let document = documents[id] else { throw ToolError.unknownDocument(id) }
        return document
    }

    public func update(_ id: String, _ index: Int, _ change: @escaping @Sendable (inout Flame) throws -> Void) throws -> Flame {
        var document = try document(id)
        guard document.library.items.indices.contains(index) else { throw ToolError.unknownFlame(index, count: document.library.items.count) }
        var flame = document.library.items[index].flame
        try change(&flame)
        document.library.items[index].flame = flame
        documents[id] = document
        return flame
    }

    public func append(_ flames: [Flame], to id: String) throws -> Range<Int> {
        var document = try document(id)
        let start = document.library.items.count
        document.library.items += flames.map { FlameItem(flame: $0) }
        documents[id] = document
        return start..<document.library.items.count
    }

    public func open(_ url: URL) throws -> String {
        add(try FlameLibrary(data: try Data(contentsOf: url)), url: url)
    }

    public func create(_ library: FlameLibrary) -> String {
        add(library, url: nil)
    }

    public func save(_ id: String, to url: URL?) throws -> URL {
        var document = try document(id)
        guard let destination = url ?? document.url else { throw ToolError.missingArgument("path") }
        try document.library.data().write(to: destination)
        document.url = destination
        documents[id] = document
        return destination
    }

    public nonisolated func preview(_ flame: Flame, maxSize: Int, quality: Double?) throws -> RenderedImage {
        try previews.render(flame, maxSize: maxSize, quality: quality)
    }

    private func add(_ library: FlameLibrary, url: URL?) -> String {
        let id = "doc\(nextNumber)"
        nextNumber += 1
        documents[id] = SessionDocument(library: library, url: url)
        return id
    }
}
