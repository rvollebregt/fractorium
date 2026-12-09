import FractoriumCore
import MCP

enum ListVariationsTool: FlameTool {
    static let definition = Tool(
        name: "list_variations", description: "List variation names, optionally filtered by a search term, with their parameter counts.",
        inputSchema: Schema.object(["search": Schema.string("Part of the name, e.g. 'julia'.")]), annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let search = arguments.optionalString("search") ?? ""
        let matches = VariationCatalog.all().filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        let lines = matches.map { $0.parameterCount == 0 ? $0.name : "\($0.name) (\($0.parameterCount) parameters)" }
        return try Output.result("\(matches.count) variations\n" + lines.joined(separator: "\n"))
    }
}

enum DescribeVariationTool: FlameTool {
    static let definition = Tool(
        name: "describe_variation", description: "Show a variation's parameters with their default value and range.",
        inputSchema: Schema.object(["name": Schema.string("Variation name, e.g. julian.")], required: ["name"]), annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let name = try arguments.string("name")
        var probe = FlameTools.random(width: 16, height: 16)
        let index = probe.addXform()
        guard probe.addVariation(name, kind: .normal, xform: index),
              let variation = probe.xforms[index].variations.first(where: { $0.name == name }) else {
            throw ToolError.invalidArgument("name", "unknown variation '\(name)'")
        }
        let lines = variation.parameters.map { "\($0.name): default \($0.defaultValue), range \($0.minimum)…\($0.maximum)" }
        return try Output.result(lines.isEmpty ? "\(name) has no parameters." : "\(name) parameters:\n" + lines.joined(separator: "\n"))
    }
}

enum ListPalettesTool: FlameTool {
    static let definition = Tool(
        name: "list_palettes",
        description: "Without a collection, list the palette collections. With a collection, list its palette names, optionally filtered.",
        inputSchema: Schema.object(["collection": Schema.string("Collection file name, e.g. flam3-palettes.xml."), "search": Schema.string("Part of the palette name."),
                                    "limit": Schema.integer("Maximum number of names (default 50).")]),
        annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        guard let name = arguments.optionalString("collection") else {
            return try Output.result(PaletteLibrary.collections().map(\.name).joined(separator: "\n"))
        }
        let search = arguments.optionalString("search") ?? ""
        let palettes = try PaletteLookup.palettes(in: name).filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        return try Output.result("\(palettes.count) palettes\n" + palettes.prefix(arguments.optionalInteger("limit") ?? 50).map(\.name).joined(separator: "\n"))
    }
}

enum SetPaletteTool: FlameTool {
    static let definition = Tool(
        name: "set_palette", description: "Give a flame a palette from a collection, by name or by index in the collection.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "collection": Schema.string("Collection file name."),
                                    "name": Schema.string("Palette name."), "index": Schema.integer("Palette index in the collection."), "preview": Schema.preview],
                                   required: ["document", "flame", "collection"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let palettes = try PaletteLookup.palettes(in: try arguments.string("collection"))
        let palette: Palette?
        if let name = arguments.optionalString("name") { palette = palettes.first { $0.name == name } }
        else { palette = arguments.optionalInteger("index").flatMap { palettes.indices.contains($0) ? palettes[$0] : nil } }
        guard let palette else { throw ToolError.invalidArgument("name", "palette not found in this collection") }
        let flame = try await session.update(try arguments.document, try arguments.flame) { $0.palette = palette }
        return try await Output.flameChanged(flame, "Applied palette \(palette.name).", arguments: arguments, session: session)
    }
}

enum AdjustPaletteTool: FlameTool {
    static let definition = Tool(
        name: "adjust_palette",
        description: "Adjust the flame's current palette: hue (−180…180 degrees), saturation (−100…100), brightness (−255…255), contrast (−100…100), blur (0…127), frequency (1…10).",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "hue": Schema.number("Hue shift."), "saturation": Schema.number("Saturation."),
                                    "brightness": Schema.number("Brightness."), "contrast": Schema.number("Contrast."), "blur": Schema.number("Blur."),
                                    "frequency": Schema.number("Frequency."), "preview": Schema.preview],
                                   required: ["document", "flame"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        var adjustment = PaletteAdjustment()
        for field in PaletteAdjustmentField.allCases {
            if let value = arguments.optionalNumber(String(describing: field)) { adjustment[keyPath: field.keyPath] = value }
        }
        let finalAdjustment = adjustment
        let flame = try await session.update(try arguments.document, try arguments.flame) { $0.palette = finalAdjustment.applied(to: $0.palette) }
        return try await Output.flameChanged(flame, "Adjusted the palette.", arguments: arguments, session: session)
    }
}

enum PaletteLookup {
    static func palettes(in name: String) throws -> [Palette] {
        guard let collection = PaletteLibrary.collections().first(where: { $0.name == name }) else {
            throw ToolError.invalidArgument("collection", "unknown collection '\(name)'; call list_palettes without arguments to see them")
        }
        return PaletteLibrary.palettes(in: collection)
    }
}
