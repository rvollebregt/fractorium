import FractoriumCore
import MCP

enum SetFlameParamsTool: FlameTool {
    static let definition = Tool(
        name: "set_flame_params",
        description: "Set flame-wide parameters. Keys: \(FlameParameter.allCases.map { String(describing: $0) }.joined(separator: ", ")).",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "params": Schema.numberMap("Parameter name to new value."), "preview": Schema.preview],
                                   required: ["document", "flame", "params"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let values = arguments.numbers(in: "params")
        guard !values.isEmpty else { throw ToolError.missingArgument("params") }
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in
            for (key, value) in values {
                guard let parameter = FlameParameter.byKey[key] else { throw ToolError.invalidArgument("params", "unknown parameter '\(key)'") }
                flame[parameter] = value
            }
        }
        return try await Output.flameChanged(flame, "Set \(values.keys.sorted().joined(separator: ", ")).", arguments: arguments, session: session)
    }
}

enum UpdateXformTool: FlameTool {
    static let definition = Tool(
        name: "update_xform",
        description: "Set transform fields. Keys: weight, colorIndex (0–1), colorSpeed, opacity (0–1), directColor.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "xform": Schema.xform, "fields": Schema.numberMap("Field name to new value."), "preview": Schema.preview],
                                   required: ["document", "flame", "xform", "fields"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let index = try arguments.integer("xform")
        let values = arguments.numbers(in: "fields")
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in
            for (key, value) in values {
                guard let field = XformField.byKey[key] else { throw ToolError.invalidArgument("fields", "unknown field '\(key)'") }
                guard flame.set(field, to: value, xform: index) else { throw ToolError.invalidArgument("xform", "transform \(index) does not exist") }
            }
        }
        return try await Output.flameChanged(flame, "Updated transform \(index).", arguments: arguments, session: session)
    }
}

enum SetAffineTool: FlameTool {
    static let definition = Tool(
        name: "set_affine",
        description: "Change a transform's pre or post affine. Give coefs {a,b,c,d,e,f} (x' = a·x + b·y + c, y' = d·x + e·y + f) and/or operations applied in order: rotate (degrees), scale (factor), flip ('horizontal' or 'vertical'), reset (true).",
        inputSchema: Schema.object([
            "document": Schema.document, "flame": Schema.flame, "xform": Schema.xform,
            "which": Schema.choice("Which affine (default pre).", ["pre", "post"]),
            "coefs": Schema.numberMap("Coefficients a–f to set."),
            "rotate": Schema.number("Degrees to rotate around the transform origin."),
            "scale": Schema.number("Factor to scale around the transform origin."),
            "flip": Schema.choice("Mirror the transform.", ["horizontal", "vertical"]),
            "reset": Schema.boolean("Reset to identity first."),
            "preview": Schema.preview
        ], required: ["document", "flame", "xform"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let index = try arguments.integer("xform")
        let kind: AffineKind = arguments.optionalString("which") == "post" ? .post : .pre
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in
            guard flame.xforms.indices.contains(index) else { throw ToolError.invalidArgument("xform", "transform \(index) does not exist") }
            flame.setAffine(transformed(flame.xforms[index].affine(kind), arguments), kind: kind, xform: index)
        }
        return try await Output.flameChanged(flame, "Updated the \(kind == .pre ? "pre" : "post") affine of transform \(index).", arguments: arguments, session: session)
    }

    static func transformed(_ start: Affine, _ arguments: Arguments) -> Affine {
        var affine = arguments.bool("reset", default: false) ? Affine.identity : start
        let coefs = arguments.numbers(in: "coefs")
        affine = Affine(a: coefs["a"] ?? affine.a, b: coefs["b"] ?? affine.b, c: coefs["c"] ?? affine.c,
                        d: coefs["d"] ?? affine.d, e: coefs["e"] ?? affine.e, f: coefs["f"] ?? affine.f)
        if let degrees = arguments.optionalNumber("rotate") { affine = AffineOperation.rotate(degrees: degrees).applied(to: affine) }
        if let factor = arguments.optionalNumber("scale") { affine = AffineOperation.scale(factor).applied(to: affine) }
        if let flip = arguments.optionalString("flip") { affine = (flip == "vertical" ? AffineOperation.flipVertical : .flipHorizontal).applied(to: affine) }
        return affine
    }
}

enum SetVariationTool: FlameTool {
    static let definition = Tool(
        name: "set_variation",
        description: "Add a variation to a transform, or change its weight and parameters if it is already there. Use list_variations and describe_variation to find names and parameters.",
        inputSchema: Schema.object([
            "document": Schema.document, "flame": Schema.flame, "xform": Schema.xform,
            "name": Schema.string("Variation name without pre_/post_ prefix, e.g. julian."),
            "kind": Schema.choice("Variation position (default normal).", ["pre", "normal", "post"]),
            "weight": Schema.number("Variation weight (default 1 when adding)."),
            "params": Schema.numberMap("Variation parameter name to value."),
            "preview": Schema.preview
        ], required: ["document", "flame", "xform", "name"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let index = try arguments.integer("xform"), name = try arguments.string("name")
        let kind = VariationKind(rawValue: arguments.optionalString("kind") ?? "normal") ?? .normal
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in
            let exists = flame.xforms.indices.contains(index) && flame.xforms[index].variations.contains { $0.name == name && $0.kind == kind }
            if !exists, !flame.addVariation(name, kind: kind, weight: arguments.optionalNumber("weight") ?? 1, xform: index) {
                throw ToolError.invalidArgument("name", "could not add '\(name)' to transform \(index); check the name and transform index")
            }
            if let weight = arguments.optionalNumber("weight") { flame.setVariationWeight(weight, name: name, kind: kind, xform: index) }
            for (parameter, value) in arguments.numbers(in: "params") where !flame.setVariationParameter(parameter, to: value, name: name, kind: kind, xform: index) {
                throw ToolError.invalidArgument("params", "'\(name)' has no parameter '\(parameter)'")
            }
        }
        return try await Output.flameChanged(flame, "Set \(kind.rawValue) \(name) on transform \(index).", arguments: arguments, session: session)
    }
}

enum RemoveVariationTool: FlameTool {
    static let definition = Tool(
        name: "remove_variation", description: "Remove a variation from a transform.",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "xform": Schema.xform, "name": Schema.string("Variation name."),
                                    "kind": Schema.choice("Variation position (default normal).", ["pre", "normal", "post"]), "preview": Schema.preview],
                                   required: ["document", "flame", "xform", "name"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let index = try arguments.integer("xform"), name = try arguments.string("name")
        let kind = VariationKind(rawValue: arguments.optionalString("kind") ?? "normal") ?? .normal
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in
            guard flame.removeVariation(name, kind: kind, xform: index) else { throw ToolError.invalidArgument("name", "transform \(index) has no \(kind.rawValue) \(name)") }
        }
        return try await Output.flameChanged(flame, "Removed \(kind.rawValue) \(name) from transform \(index).", arguments: arguments, session: session)
    }
}

enum SetXaosTool: FlameTool {
    static let definition = Tool(
        name: "set_xaos", description: "Set how strongly transform 'to' follows transform 'from' (xaos weight, 0 disables the path, 1 is neutral).",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "from": Schema.integer("Source transform."), "to": Schema.integer("Target transform."),
                                    "value": Schema.number("Weight, 0 or more."), "preview": Schema.preview],
                                   required: ["document", "flame", "from", "to", "value"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let from = try arguments.integer("from"), to = try arguments.integer("to"), value = try arguments.number("value")
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in
            guard flame.setXaos(from: from, to: to, value: value) else { throw ToolError.invalidArgument("from", "transforms \(from) and \(to) must both be regular transforms") }
        }
        return try await Output.flameChanged(flame, "Set xaos \(from) → \(to) to \(value).", arguments: arguments, session: session)
    }
}

enum EditXformsTool: FlameTool {
    static let definition = Tool(
        name: "edit_xforms",
        description: "Add, duplicate or delete a transform. action: add (new linear transform), add_final, duplicate (copy of xform), delete (xform).",
        inputSchema: Schema.object(["document": Schema.document, "flame": Schema.flame, "action": Schema.choice("What to do.", ["add", "add_final", "duplicate", "delete"]),
                                    "xform": Schema.xform, "preview": Schema.preview],
                                   required: ["document", "flame", "action"]))

    static func run(_ arguments: Arguments, session: any FlameStore) async throws -> CallTool.Result {
        let action = try arguments.string("action")
        let flame = try await session.update(try arguments.document, try arguments.flame) { flame in try apply(action, to: &flame, arguments) }
        return try await Output.flameChanged(flame, "Done: \(action).", arguments: arguments, session: session)
    }

    private static func apply(_ action: String, to flame: inout Flame, _ arguments: Arguments) throws {
        switch action {
        case "add": flame.addXform()
        case "add_final": guard flame.addFinalXform() else { throw ToolError.operationFailed("The flame already has a final transform.") }
        case "duplicate": guard flame.duplicateXform(try arguments.integer("xform")) != nil else { throw ToolError.invalidArgument("xform", "not a regular transform") }
        case "delete": guard flame.deleteXform(try arguments.integer("xform")) else { throw ToolError.invalidArgument("xform", "cannot delete this transform") }
        default: throw ToolError.invalidArgument("action", "use add, add_final, duplicate or delete")
        }
    }
}
