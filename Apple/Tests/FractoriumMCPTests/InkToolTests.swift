import FractoriumCore
@testable import FractoriumMCPKit
import MCP
import Testing

@Suite(.serialized)
struct InkToolTests {
    @Test func setInkAppliesPresetAndOverrides() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let result = await dispatcher.call("set_ink", arguments: [
            "document": "doc1", "flame": 4, "preview": false, "preset": "riso", "paper": "#F3EAD6",
            "inks": "glowHue", "autoExposure": false, "tone": ["grain": 0.2, "definition": 0.7]
        ])
        #expect(result.isError == false)
        let style = try await dispatcher.session.flame("doc1", 4).ink
        #expect(style.enabled)
        #expect(style.paper.hex == "#F3EAD6")
        #expect(style.colorSource == .glowHue)
        #expect(style.autoExposure == false)
        #expect(abs(style.grain - 0.2) < 0.0001 && abs(style.definition - 0.7) < 0.0001)
        #expect(MCPTestSupport.text(result).contains("\"mode\" : \"ink\""))
    }

    @Test func setInkSwitchesBackToGlow() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        _ = await dispatcher.call("set_ink", arguments: ["document": "doc1", "flame": 0, "preview": false, "mode": "ink"])
        _ = await dispatcher.call("set_ink", arguments: ["document": "doc1", "flame": 0, "preview": false, "mode": "glow"])
        #expect(try await dispatcher.session.flame("doc1", 0).ink.enabled == false)
    }

    @Test func setInkRejectsUnknownToneKeys() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        let result = await dispatcher.call("set_ink", arguments: ["document": "doc1", "flame": 0, "tone": ["sparkle": 1]])
        #expect(result.isError == true)
        #expect(MCPTestSupport.text(result).contains("sparkle"))
    }

    @Test func getFlameReportsInkStyle() async throws {
        let dispatcher = try MCPTestSupport.dispatcher()
        _ = await MCPTestSupport.openExamples(dispatcher)
        _ = await dispatcher.call("set_ink", arguments: ["document": "doc1", "flame": 4, "preview": false, "mode": "ink", "inks": "glowHue"])
        let text = MCPTestSupport.text(await dispatcher.call("get_flame", arguments: ["document": "doc1", "flame": 4, "detail": "full"]))
        #expect(text.contains("\"mode\" : \"ink\""))
        #expect(text.contains("\"inks\" : \"glowHue\""))
    }
}
