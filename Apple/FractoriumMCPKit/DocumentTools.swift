import Foundation
import FractoriumCore
import MCP

enum GetStatusTool: FlameTool {
    static let definition = Tool(
        name: "get_status", description: "Show the renderer and the open documents with their flame counts.",
        inputSchema: Schema.object([:]), annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        var lines = ["Mode: \(session.modeDescription)", "Renderer: \(session.rendererKind == .gpu ? "GPU (\(FractoriumEngine.gpuBackend.displayName)), single precision" : "CPU, double precision")"]
        for id in await session.documentIDs() {
            let document = try await session.document(id)
            lines.append("\(id): \(document.library.items.count) flames, \(document.url?.path ?? "unsaved")")
        }
        return try Output.result(lines.joined(separator: "\n"))
    }
}

enum OpenFileTool: FlameTool {
    static let definition = Tool(
        name: "open_file", description: "Open a .flame file and return its document id and flames.",
        inputSchema: Schema.object(["path": Schema.string("Absolute path of the .flame file.")], required: ["path"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let url = URL(fileURLWithPath: try arguments.string("path"))
        let id = try await session.open(url)
        let library = try await session.document(id).library
        return try Output.result("Opened \(url.lastPathComponent) as \(id).\n" + FlameListing.lines(library).joined(separator: "\n"))
    }
}

enum NewDocumentTool: FlameTool {
    static let definition = Tool(
        name: "new_document", description: "Create a new document containing one random flame.",
        inputSchema: Schema.object(["seedFlames": Schema.integer("Number of random flames to start with (default 1).")]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let count = min(max(arguments.optionalInteger("seedFlames") ?? 1, 1), 9)
        let library = FlameLibrary(items: (0..<count).map { _ in FlameItem(flame: FlameTools.random()) })
        let id = try await session.create(library)
        return try Output.result("Created \(id).\n" + FlameListing.lines(library).joined(separator: "\n"))
    }
}

enum ListFlamesTool: FlameTool {
    static let definition = Tool(
        name: "list_flames", description: "List the flames in a document with their index, name and structure.",
        inputSchema: Schema.object(["document": Schema.document], required: ["document"]), annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        try Output.result(FlameListing.lines(try await session.document(try arguments.document).library).joined(separator: "\n"))
    }
}

enum GetFlameTool: FlameTool {
    static let definition = Tool(
        name: "get_flame",
        description: "Describe one flame as JSON. detail 'summary' gives name, size and variations; 'full' adds every parameter, transform, affine, variation parameter and xaos weight.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "detail": Schema.choice("Level of detail (default summary).", ["summary", "full"])],
                                   required: ["document", "flame"]),
        annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let flame = try await session.flame(try arguments.document, try arguments.flame)
        let full = arguments.optionalString("detail") == "full"
        return try Output.result(full ? try Output.json(FlameDescription(flame: flame)) : try Output.json(FlameSummary(flame: flame)))
    }
}

enum SaveFileTool: FlameTool {
    static let definition = Tool(
        name: "save_file", description: "Save a document as a .flame file. Without a path it overwrites the file it was opened from.",
        inputSchema: Schema.object(["document": Schema.document, "path": Schema.string("Absolute destination path (optional).")], required: ["document"]),
        annotations: .init(destructiveHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let id = try arguments.document
        let url = try await session.save(id, to: arguments.optionalString("path").map(URL.init(fileURLWithPath:)))
        let count = try await session.document(id).library.items.count
        return try Output.result("Saved \(count) flames to \(url.path).")
    }
}

enum GetFlameXMLTool: FlameTool {
    static let definition = Tool(
        name: "get_flame_xml", description: "Return the flame as flam3 XML.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame], required: ["document", "flame"]),
        annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        try Output.result(try await session.flame(try arguments.document, try arguments.flame).xml)
    }
}

enum SetFlameXMLTool: FlameTool {
    static let definition = Tool(
        name: "set_flame_xml", description: "Replace a flame with the first flame in the given flam3 XML.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "xml": Schema.string("flam3 XML containing a <flame> element."), "preview": Schema.preview],
                                   required: ["document", "flame", "xml"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        guard let parsed = try FlameFileIO.load(xml: try arguments.string("xml")).first else { throw ToolError.invalidArgument("xml", "no flame found") }
        let flame = try await session.update(try arguments.document, try arguments.flame) { $0 = parsed }
        return try await Output.flameChanged(flame, "Replaced the flame.", arguments: arguments, session: session)
    }
}

enum FlameListing {
    static func lines(_ library: FlameLibrary) -> [String] {
        library.items.enumerated().map { index, item in "\(index): \(item.flame.displayName) — \(item.flame.structureSummary), \(item.flame.width)x\(item.flame.height)" }
    }
}
