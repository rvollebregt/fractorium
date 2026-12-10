import FractoriumCore
import MCP

enum NewRandomFlameTool: FlameTool {
    static let definition = Tool(
        name: "new_random_flame", description: "Append a random flame to a document.",
        inputSchema: Schema.object(["document": Schema.document, "width": Schema.integer("Width (default 1280)."), "height": Schema.integer("Height (default 720)."), "preview": Schema.preview],
                                   required: ["document"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let flame = FlameTools.random(width: arguments.optionalInteger("width") ?? 1280, height: arguments.optionalInteger("height") ?? 720)
        let range = try await session.append([flame], to: try arguments.document)
        return try await Output.flameChanged(flame, "Added random flame as flame \(range.lowerBound).", arguments: arguments, session: session)
    }
}

enum MutateFlameTool: FlameTool {
    static let modes = Dictionary(uniqueKeysWithValues: MutationMode.allCases.map { (String(describing: $0), $0) })

    static let definition = Tool(
        name: "mutate_flame",
        description: "Create mutated copies of a flame, append them to the document and return a contact sheet in index order.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame,
                                    "mode": Schema.choice("What to mutate.", MutationMode.allCases.map { String(describing: $0) }),
                                    "count": Schema.integer("Number of candidates, 1–9 (default 4).")],
                                   required: ["document", "flame", "mode"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        guard let mode = modes[try arguments.string("mode")] else { throw ToolError.invalidArgument("mode", "unknown mode") }
        let id = try arguments.document
        let source = try await session.flame(id, try arguments.flame)
        let candidates = (0..<min(max(arguments.optionalInteger("count") ?? 4, 1), 9)).map { _ in FlameTools.mutated(source, mode: mode) }
        let range = try await session.append(candidates, to: id)
        let sheet = try await ContactSheet.render(candidates, session: session, cellSize: 256)
        return try Output.result("Added candidates as flames \(range.lowerBound)–\(range.upperBound - 1), left to right, top to bottom.", preview: sheet)
    }
}

enum CrossFlamesTool: FlameTool {
    static let definition = Tool(
        name: "cross_flames", description: "Breed two flames of a document into a new flame appended to it.",
        inputSchema: Schema.object(["document": Schema.document, "first": Schema.integer("First parent flame."), "second": Schema.integer("Second parent flame."),
                                    "mode": Schema.choice("How to combine (default interpolate).", CrossMode.allCases.map { String(describing: $0) }), "preview": Schema.preview],
                                   required: ["document", "first", "second"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let id = try arguments.document
        let mode = CrossMode.allCases.first { String(describing: $0) == arguments.optionalString("mode") } ?? .interpolate
        let child = FlameTools.crossed(try await session.flame(id, try arguments.integer("first")), try await session.flame(id, try arguments.integer("second")), mode: mode)
        let range = try await session.append([child], to: id)
        return try await Output.flameChanged(child, "Added the child as flame \(range.lowerBound).", arguments: arguments, session: session)
    }
}

enum AddSymmetryTool: FlameTool {
    static let definition = Tool(
        name: "add_symmetry", description: "Add symmetry transforms to a flame.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame,
                                    "kind": Schema.choice("Symmetry type.", SymmetryKind.allCases.map { String(describing: $0) }), "preview": Schema.preview],
                                   required: ["document", "flame", "kind"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        guard let kind = SymmetryKind.allCases.first(where: { String(describing: $0) == arguments.optionalString("kind") }) else {
            throw ToolError.invalidArgument("kind", "use reflective, rotational or both")
        }
        let flame = try await session.update(try arguments.document, try arguments.flame) { $0.addSymmetry(kind) }
        return try await Output.flameChanged(flame, "Added \(kind.label.lowercased()).", arguments: arguments, session: session)
    }
}

enum ContactSheet {
    static func render(_ flames: [Flame], session: any FlameStore, cellSize: Int) async throws -> RenderedImage {
        var images: [RenderedImage] = []
        for flame in flames {
            images.append(try await session.preview(flame, maxSize: cellSize, quality: 60))
        }
        return try RenderedImage.contactSheet(images, columns: min(3, max(images.count, 1)), cellSize: cellSize)
    }
}
