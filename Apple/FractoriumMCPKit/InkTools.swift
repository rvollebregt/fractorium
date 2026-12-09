import FractoriumCore
import MCP

struct InkDescription: Encodable {
    let mode: String
    let paper: String
    let inks: String
    let autoExposure: Bool
    let tone: [String: Double]

    init(style: InkStyle) {
        mode = style.enabled ? "ink" : "glow"
        paper = style.paper.hex
        inks = style.colorSource.rawValue
        autoExposure = style.autoExposure
        tone = Dictionary(uniqueKeysWithValues: InkTone.allCases.map { ($0.rawValue, style[keyPath: $0.keyPath]) })
    }
}

enum InkTone: String, CaseIterable {
    case exposure, definition, faint, cores, paperThreshold, smoothing, grain

    var keyPath: WritableKeyPath<InkStyle, Double> {
        switch self {
        case .exposure: \.exposure
        case .definition: \.definition
        case .faint: \.faint
        case .cores: \.cores
        case .paperThreshold: \.paperThreshold
        case .smoothing: \.smoothing
        case .grain: \.grain
        }
    }
}

enum SetInkTool: FlameTool {
    static let definition = Tool(
        name: "set_ink",
        description: "Switch a flame between glow (light on black) and ink (ink on paper) rendering and set the ink style. A preset is applied first, then the other fields. Tone keys: \(InkTone.allCases.map(\.rawValue).joined(separator: ", ")). Higher exposure gives a lighter image with less ink.",
        inputSchema: Schema.object([
            "document": Schema.document, "flame": Schema.flame,
            "mode": Schema.choice("Rendering mode.", ["glow", "ink"]),
            "preset": Schema.choice("Ink style preset; sets the tone keys only.", InkPreset.allCases.map(\.rawValue)),
            "paper": Schema.string("Paper color as #RRGGBB."),
            "inks": Schema.choice("How the palette colors become inks: palette uses them as they are, glowHue keeps their hue and saturation at full lightness.", InkStyle.ColorSource.allCases.map(\.rawValue)),
            "autoExposure": Schema.boolean("Give full ink at the flame's 99th density percentile."),
            "tone": Schema.numberMap("Tone key to new value."),
            "preview": Schema.preview
        ], required: ["document", "flame"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in
            flame.ink = try styled(flame.ink, arguments)
        }
        return try await Output.flameChanged(flame, "Ink style: " + (try Output.json(InkDescription(style: flame.ink))), arguments: arguments, session: session)
    }

    static func styled(_ start: InkStyle, _ arguments: Arguments) throws -> InkStyle {
        var style = start
        if let name = arguments.optionalString("preset") {
            guard let preset = InkPreset(rawValue: name) else { throw ToolError.invalidArgument("preset", "unknown preset '\(name)'") }
            style = preset.applied(to: style)
        }
        if let mode = arguments.optionalString("mode") { style.enabled = mode == "ink" }
        if let paper = arguments.optionalString("paper") { style.paper = InkColor(hex: paper) }
        if let inks = arguments.optionalString("inks") {
            guard let source = InkStyle.ColorSource(rawValue: inks) else { throw ToolError.invalidArgument("inks", "unknown ink source '\(inks)'") }
            style.colorSource = source
        }
        style.autoExposure = arguments.bool("autoExposure", default: style.autoExposure)
        for (key, value) in arguments.numbers(in: "tone") {
            guard let tone = InkTone(rawValue: key) else { throw ToolError.invalidArgument("tone", "unknown tone key '\(key)'") }
            style[keyPath: tone.keyPath] = value
        }
        return style
    }
}
