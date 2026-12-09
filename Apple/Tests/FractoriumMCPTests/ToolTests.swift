import Foundation
import FractoriumCore
@testable import FractoriumMCPKit
import MCP
import Testing

enum MCPTestSupport {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let examples = repository.appending(path: "Apple/Tests/Fixtures/b33rheart_examples.flame")

    static func dispatcher() throws -> ToolDispatcher {
        try ServerSetup.startEngine(resourceDirectories: [repository.appending(path: "Data")])
        return ToolDispatcher(session: FlameSession(rendererKind: .cpu))
    }

    static func text(_ result: CallTool.Result) -> String {
        result.content.compactMap { if case .text(let text, _, _) = $0 { text } else { nil } }.joined(separator: "\n")
    }

    static func imageCount(_ result: CallTool.Result) -> Int {
        result.content.filter { if case .image(_, let mime, _, _) = $0 { mime == "image/jpeg" } else { false } }.count
    }

    static func openExamples(_ dispatcher: ToolDispatcher) async -> CallTool.Result {
        await dispatcher.call("open_file", arguments: ["path": .string(examples.path)])
    }
}

@Suite(.serialized)
struct ToolTests {
    @Test func everyToolHasAUniqueNameDescriptionAndObjectSchema() throws {
        let definitions = try MCPTestSupport.dispatcher().definitions
        #expect(definitions.count == ToolDispatcher.tools.count)
        #expect(Set(definitions.map(\.name)).count == definitions.count)
        for tool in definitions {
            #expect(tool.description?.isEmpty == false)
            #expect(tool.inputSchema.objectValue?["type"]?.stringValue == "object")
        }
    }

    @Test func openFileListsFlames() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        let result = await MCPTestSupport.openExamples(dispatcher)
        #expect(result.isError == false)
        #expect(MCPTestSupport.text(result).contains("doc1"))
        #expect(MCPTestSupport.text(result).contains("4: Ethereal passage by b33rheart"))
    }

    @Test func getFlameFullDescribesTransforms() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let result = await dispatcher.call("get_flame", arguments: ["document": "doc1", "flame": 4, "detail": "full"])
        let text = MCPTestSupport.text(result)
        #expect(text.contains("\"bcircle\""))
        #expect(text.contains("\"isFinal\" : true"))
        #expect(text.contains("\"brightness\" : 9.6"))
    }

    @Test func setFlameParamsChangesValueAndReturnsPreview() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let result = await dispatcher.call("set_flame_params", arguments: ["document": "doc1", "flame": 4, "params": ["gamma": 3, "brightness": 5.5]])
        #expect(result.isError == false)
        #expect(MCPTestSupport.imageCount(result) == 1)
        let flame = try await dispatcher.session.flame("doc1", 4)
        #expect(flame[.gamma] == 3 && flame[.brightness] == 5.5)
    }

    @Test func editsTransformsVariationsAffinesAndXaos() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let base: [String: Value] = ["document": "doc1", "flame": 4, "preview": false]
        #expect(await dispatcher.call("update_xform", arguments: base.merging(["xform": 1, "fields": ["weight": 0.6]]) { $1 }).isError == false)
        #expect(await dispatcher.call("set_variation", arguments: base.merging(["xform": 1, "name": "julian", "weight": 0.4, "params": ["power": 3]]) { $1 }).isError == false)
        #expect(await dispatcher.call("set_affine", arguments: base.merging(["xform": 1, "rotate": 30, "coefs": ["c": 0.25]]) { $1 }).isError == false)
        #expect(await dispatcher.call("set_xaos", arguments: base.merging(["from": 0, "to": 1, "value": 0]) { $1 }).isError == false)
        let xform = try await dispatcher.session.flame("doc1", 4).xforms[1]
        #expect(xform.weight == 0.6)
        #expect(xform.variations.first { $0.name == "julian" }?.parameters.first { $0.name == "power" }?.value == 3)
        #expect(abs(xform.preAffine.c - 0.25) < 1e-9)
        #expect(try await dispatcher.session.flame("doc1", 4).xforms[0].xaos[1] == 0)
    }

    @Test func badArgumentsReturnHelpfulErrors() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let missing = await dispatcher.call("get_flame", arguments: ["document": "doc1"])
        #expect(missing.isError == true && MCPTestSupport.text(missing).contains("'flame'"))
        let outOfRange = await dispatcher.call("get_flame", arguments: ["document": "doc1", "flame": 99])
        #expect(MCPTestSupport.text(outOfRange).contains("14 flames"))
        let unknown = await dispatcher.call("set_flame_params", arguments: ["document": "doc1", "flame": 0, "params": ["sparkle": 1]])
        #expect(MCPTestSupport.text(unknown).contains("sparkle"))
        #expect(await dispatcher.call("no_such_tool", arguments: nil).isError == true)
    }

    @Test func renderPreviewReturnsJpeg() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let result = await dispatcher.call("render_preview", arguments: ["document": "doc1", "flame": 4, "maxSize": 256, "quality": 20])
        #expect(MCPTestSupport.imageCount(result) == 1)
        #expect(MCPTestSupport.text(result).contains("256x144"))
    }

    @Test func renderFinalWritesTheFile() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let url = FileManager.default.temporaryDirectory.appending(path: "mcp-final-\(UUID().uuidString).jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let result = await dispatcher.call("render_final", arguments: ["document": "doc1", "flame": 5, "path": .string(url.path), "width": 320, "height": 180, "quality": 20, "device": "cpu"])
        #expect(result.isError == false)
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(MCPTestSupport.text(result).contains("JPEG"))
    }

    @Test func explorationAppendsFlamesAndReturnsContactSheet() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let mutated = await dispatcher.call("mutate_flame", arguments: ["document": "doc1", "flame": 0, "mode": "allCoefficients", "count": 3])
        #expect(MCPTestSupport.imageCount(mutated) == 1)
        #expect(MCPTestSupport.text(mutated).contains("14–16"))
        #expect(await dispatcher.call("cross_flames", arguments: ["document": "doc1", "first": 0, "second": 4, "preview": false]).isError == false)
        #expect(await dispatcher.call("add_symmetry", arguments: ["document": "doc1", "flame": 0, "kind": "rotational", "preview": false]).isError == false)
        #expect(try await dispatcher.session.document("doc1").library.items.count == 18)
    }

    @Test func palettesCanBeListedAppliedAndAdjusted() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        #expect(MCPTestSupport.text(await dispatcher.call("list_palettes", arguments: nil)).contains("flam3-palettes.xml"))
        #expect(await dispatcher.call("set_palette", arguments: ["document": "doc1", "flame": 0, "collection": "flam3-palettes.xml", "index": 5, "preview": false]).isError == false)
        let before = try await dispatcher.session.flame("doc1", 0).palette
        #expect(await dispatcher.call("adjust_palette", arguments: ["document": "doc1", "flame": 0, "hue": 90, "preview": false]).isError == false)
        #expect(try await dispatcher.session.flame("doc1", 0).palette != before)
    }

    @Test func variationsCanBeListedAndDescribed() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        #expect(MCPTestSupport.text(await dispatcher.call("list_variations", arguments: ["search": "julia"])).contains("julian (2 parameters)"))
        let described = MCPTestSupport.text(await dispatcher.call("describe_variation", arguments: ["name": "julian"]))
        #expect(described.contains("power") && described.contains("dist"))
    }

    @Test func saveFileWritesAReadableDocument() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await dispatcher.call("new_document", arguments: ["seedFlames": 2])
        let url = FileManager.default.temporaryDirectory.appending(path: "mcp-save-\(UUID().uuidString).flame")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await dispatcher.call("save_file", arguments: ["document": "doc1", "path": .string(url.path)]).isError == false)
        #expect(try FlameFileIO.load(from: url).count == 2)
    }
}
