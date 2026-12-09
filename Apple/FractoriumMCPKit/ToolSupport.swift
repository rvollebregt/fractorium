import Foundation
import FractoriumCore
import MCP

public protocol FlameTool: Sendable {
    static var definition: Tool { get }
    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result
}

public struct Arguments: Sendable {
    let values: [String: Value]

    public init(_ values: [String: Value]?) {
        self.values = values ?? [:]
    }

    func string(_ key: String) throws -> String {
        guard let value = values[key]?.stringValue else { throw ToolError.missingArgument(key) }
        return value
    }

    func optionalString(_ key: String) -> String? { values[key]?.stringValue }

    func number(_ key: String) throws -> Double {
        guard let value = optionalNumber(key) else { throw ToolError.missingArgument(key) }
        return value
    }

    func optionalNumber(_ key: String) -> Double? {
        values[key].flatMap { $0.doubleValue ?? $0.intValue.map(Double.init) }
    }

    func integer(_ key: String) throws -> Int { Int(try number(key)) }
    func optionalInteger(_ key: String) -> Int? { optionalNumber(key).map { Int($0) } }
    func bool(_ key: String, default fallback: Bool) -> Bool { values[key]?.boolValue ?? fallback }
    func object(_ key: String) -> [String: Value] { values[key]?.objectValue ?? [:] }
    func array(_ key: String) -> [Value] { values[key]?.arrayValue ?? [] }

    func numbers(in key: String) -> [String: Double] {
        object(key).compactMapValues { $0.doubleValue ?? $0.intValue.map(Double.init) }
    }

    var document: String { get throws { try string("document") } }
    var flame: Int { get throws { try integer("flame") } }
}

enum Schema {
    static func object(_ properties: [String: Value], required: [String] = []) -> Value {
        .object(["type": "object", "properties": .object(properties), "required": .array(required.map(Value.string))])
    }

    static func string(_ description: String) -> Value { .object(["type": "string", "description": .string(description)]) }
    static func number(_ description: String) -> Value { .object(["type": "number", "description": .string(description)]) }
    static func integer(_ description: String) -> Value { .object(["type": "integer", "description": .string(description)]) }
    static func boolean(_ description: String) -> Value { .object(["type": "boolean", "description": .string(description)]) }

    static func choice(_ description: String, _ values: [String]) -> Value {
        .object(["type": "string", "description": .string(description), "enum": .array(values.map(Value.string))])
    }

    static func numberMap(_ description: String) -> Value {
        .object(["type": "object", "description": .string(description), "additionalProperties": .object(["type": "number"])])
    }

    static let document = string("Document id from open_file or new_document, e.g. doc1.")
    static let flame = integer("Zero-based index of the flame in the document.")
    static let xform = integer("Zero-based transform index; the final transform comes after the regular ones.")
    static let preview = boolean("Return a preview image of the result (default true).")
}

enum Output {
    static func text(_ text: String) -> Tool.Content {
        .text(text: text, annotations: nil, _meta: nil)
    }

    static func image(_ image: RenderedImage) throws -> Tool.Content {
        .image(data: try image.jpegData().base64EncodedString(), mimeType: "image/jpeg", annotations: nil, _meta: nil)
    }

    static func json<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func result(_ text: String, preview: RenderedImage? = nil) throws -> CallTool.Result {
        CallTool.Result(content: [Output.text(text)] + (try preview.map { [try Output.image($0)] } ?? []), isError: false)
    }

    static func flameChanged(_ flame: Flame, _ message: String, arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let summary = try json(FlameSummary(flame: flame))
        guard arguments.bool("preview", default: true) else { return try result("\(message)\n\(summary)") }
        return try result("\(message)\n\(summary)", preview: try await session.preview(flame, maxSize: 640, quality: nil))
    }
}

extension FlameParameter {
    static let byKey: [String: FlameParameter] = Dictionary(uniqueKeysWithValues: allCases.map { (String(describing: $0), $0) })
}

extension XformField {
    static let byKey: [String: XformField] = Dictionary(uniqueKeysWithValues: allCases.map { (String(describing: $0), $0) })
}
