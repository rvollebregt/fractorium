import Foundation
import FractoriumCore
import MCP

enum RenderPreviewTool: FlameTool {
    static let definition = Tool(
        name: "render_preview", description: "Render a flame quickly and return it as a JPEG image.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "maxSize": Schema.integer("Longest edge in pixels, at most 1024 (default 768)."),
                                    "quality": Schema.number("Render quality (default the flame's quality, capped at 150).")],
                                   required: ["document", "flame"]),
        annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let flame = try await session.flame(try arguments.document, try arguments.flame)
        let size = min(max(arguments.optionalInteger("maxSize") ?? 768, 64), 1024)
        let clock = ContinuousClock()
        var image: RenderedImage?
        let elapsed = try await clock.measure { image = try await session.preview(flame, maxSize: size, quality: arguments.optionalNumber("quality")) }
        return try Output.result("\(flame.displayName): \(image!.width)x\(image!.height), rendered in \(elapsed.formatted(.units(allowed: [.milliseconds])))", preview: image)
    }
}

enum RenderContactSheetTool: FlameTool {
    static let definition = Tool(
        name: "render_contact_sheet", description: "Render several flames of a document into one grid image, in the order given.",
        inputSchema: Schema.object(["document": Schema.document, "flames": .object(["type": "array", "items": .object(["type": "integer"]), "description": "Flame indexes."]),
                                    "cellSize": Schema.integer("Cell size in pixels (default 256).")],
                                   required: ["document", "flames"]),
        annotations: .init(readOnlyHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let id = try arguments.document
        let indexes = arguments.array("flames").compactMap(\.intValue)
        guard !indexes.isEmpty else { throw ToolError.missingArgument("flames") }
        var flames: [Flame] = []
        for index in indexes { flames.append(try await session.flame(id, index)) }
        let sheet = try await ContactSheet.render(flames, session: session, cellSize: min(max(arguments.optionalInteger("cellSize") ?? 256, 96), 512))
        return try Output.result("Flames \(indexes.map(String.init).joined(separator: ", ")), left to right, top to bottom.", preview: sheet)
    }
}

enum RenderFinalTool: FlameTool {
    static let formats = Dictionary(uniqueKeysWithValues: ImageFormat.allCases.map { ($0.fileExtension == "png" && $0 == .png16 ? "png16" : $0.fileExtension, $0) })

    static let definition = Tool(
        name: "render_final",
        description: "Render a flame at full quality to an image file. device 'gpu' is single precision; 'cpu' is double precision.",
        inputSchema: Schema.object([
            "document": Schema.document, "flame": Schema.flame, "path": Schema.string("Absolute output path."),
            "width": Schema.integer("Width (default the flame's)."), "height": Schema.integer("Height (default the flame's)."),
            "quality": Schema.number("Quality (default the flame's)."), "supersample": Schema.integer("Supersample 1–4 (default the flame's)."),
            "format": Schema.choice("Image format (default from the path extension, else png).", ["png", "png16", "jpg", "exr"]),
            "device": Schema.choice("Renderer (default gpu when available).", ["gpu", "cpu"]),
            "transparent": Schema.boolean("Transparent background (png and exr).")
        ], required: ["document", "flame", "path"]),
        annotations: .init(destructiveHint: true))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let flame = try await session.flame(try arguments.document, try arguments.flame)
        let url = URL(fileURLWithPath: try arguments.string("path"))
        let settings = settings(for: flame, url: url, arguments: arguments, defaultDevice: session.rendererKind)
        let job = try FinalRenderJob(settings: settings, outputs: [.init(flame: flame, url: url)])
        let clock = ContinuousClock()
        let elapsed = try await clock.measure { _ = try await job.run { _ in } }
        let detail = "\(settings.width)x\(settings.height), quality \(Int(settings.quality)), supersample \(settings.supersample), \(settings.format.rawValue), \(settings.device == .gpu ? "GPU" : "CPU")"
        return try Output.result("Wrote \(url.path) (\(detail)) in \(elapsed.formatted(.units(allowed: [.seconds, .milliseconds]))).")
    }

    static func settings(for flame: Flame, url: URL, arguments: Arguments, defaultDevice: FlameRenderer.Kind) -> FinalRenderSettings {
        var settings = FinalRenderSettings(flame: flame)
        settings.width = arguments.optionalInteger("width") ?? settings.width
        settings.height = arguments.optionalInteger("height") ?? settings.height
        settings.quality = arguments.optionalNumber("quality") ?? settings.quality
        settings.supersample = min(max(arguments.optionalInteger("supersample") ?? settings.supersample, 1), 4)
        settings.format = formats[arguments.optionalString("format") ?? url.pathExtension.lowercased()] ?? .png
        settings.device = arguments.optionalString("device") == "cpu" || !FractoriumEngine.gpuAvailable ? .cpu : (arguments.optionalString("device") == "gpu" ? .gpu : defaultDevice)
        settings.transparent = arguments.bool("transparent", default: false)
        return settings
    }
}
