import Foundation
import FractoriumCore
import FractoriumMCPKit
import MCP
import Testing
@testable import Fractorium

@MainActor
@Suite(.serialized)
struct LiveModeTests {
    private let document = FlameDocument()
    private let undoManager = UndoManager()

    private func registered() -> (String, ToolDispatcher) {
        let id = LiveDocuments.shared.register(document, undoManager: undoManager, url: nil)
        return (id, ToolDispatcher(session: LiveStore(rendererKind: .cpu)))
    }

    private func text(_ result: CallTool.Result) -> String {
        result.content.compactMap { if case .text(let text, _, _) = $0 { text } else { nil } }.joined(separator: "\n")
    }

    @Test func statusReportsLiveModeAndOpenDocuments() async {
        let (id, dispatcher) = registered()
        defer { LiveDocuments.shared.unregister(document) }
        let status = text(await dispatcher.call("get_status", arguments: nil))
        #expect(status.contains("Mode: live"))
        #expect(status.contains("\(id): 1 flames"))
    }

    @Test func claudeEditsTheOpenDocumentAndCanBeUndone() async {
        let (id, dispatcher) = registered()
        defer { LiveDocuments.shared.unregister(document) }
        let original = document.library.items[0].flame[.gamma]
        let result = await dispatcher.call("set_flame_params", arguments: ["document": .string(id), "flame": 0, "params": ["gamma": 3.75], "preview": false])
        #expect(result.isError == false)
        #expect(document.library.items[0].flame[.gamma] == 3.75)
        #expect(undoManager.undoActionName == "Claude: set_flame_params")
        undoManager.undo()
        #expect(document.library.items[0].flame[.gamma] == original)
    }

    @Test func claudeCanAddFlamesToTheOpenDocument() async {
        let (id, dispatcher) = registered()
        defer { LiveDocuments.shared.unregister(document) }
        _ = await dispatcher.call("new_random_flame", arguments: ["document": .string(id), "preview": false])
        #expect(document.library.items.count == 2)
        #expect(undoManager.undoActionName == "Claude: new_random_flame")
        undoManager.undo()
        #expect(document.library.items.count == 1)
    }

    @Test func liveActivityMarksClaudeConnected() async {
        let (_, dispatcher) = registered()
        defer { LiveDocuments.shared.unregister(document) }
        _ = await dispatcher.call("get_status", arguments: nil)
        #expect(LiveActivity.shared.isConnected(at: Date()))
        #expect(!LiveActivity.shared.isConnected(at: Date().addingTimeInterval(LiveActivity.connectedInterval + 1)))
    }

    @Test func unknownDocumentIsReported() async {
        let dispatcher = ToolDispatcher(session: LiveStore(rendererKind: .cpu))
        let result = await dispatcher.call("list_flames", arguments: ["document": "doc999"])
        #expect(result.isError == true)
    }

    @Test func bridgeDoesNotStartWhileTesting() {
        #expect(LiveBridge.isRunningTests)
    }

    @Test func mcpServerEditsTheOpenDocumentThroughTheSocket() async throws {
        let (id, _) = registered()
        defer { LiveDocuments.shared.unregister(document) }
        let path = FileManager.default.temporaryDirectory.appending(path: "fl-\(UUID().uuidString.prefix(8)).sock").path
        let server = try UnixSocketServer(path: path, handler: LiveServerHandler.handler(for: ToolDispatcher(session: LiveStore(rendererKind: .cpu))))
        defer { server.stop() }
        let mcp = Bundle.main.bundleURL.appending(path: "Contents/MacOS/fractorium-mcp")
        let response = try await Task.detached {
            try LiveProcessHarness.callTool(executable: mcp, socket: path, tool: "set_flame_params",
                                            arguments: ["document": id, "flame": 0, "params": ["brightness": 7.25], "preview": false])
        }.value
        #expect(response.contains("Set brightness"))
        #expect(document.library.items[0].flame[.brightness] == 7.25)
        #expect(undoManager.undoActionName == "Claude: set_flame_params")
    }
}

enum LiveProcessHarness {
    static func callTool(executable: URL, socket: String, tool: String, arguments: [String: Any]) throws -> String {
        let process = Process()
        process.executableURL = executable
        process.environment = ProcessInfo.processInfo.environment.merging([LiveSocket.environmentKey: socket]) { $1 }
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer { process.terminate() }
        let messages: [[String: Any]] = [
            ["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": "2025-06-18", "capabilities": [String: Any](), "clientInfo": ["name": "live-test", "version": "1"]]],
            ["jsonrpc": "2.0", "method": "notifications/initialized"],
            ["jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": ["name": tool, "arguments": arguments]]
        ]
        for message in messages {
            input.fileHandleForWriting.write(try JSONSerialization.data(withJSONObject: message) + Data([0x0A]))
            Thread.sleep(forTimeInterval: 0.3)
        }
        return try readResponse(id: 2, from: output.fileHandleForReading)
    }

    private static func readResponse(id: Int, from handle: FileHandle) throws -> String {
        var buffer = Data()
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            buffer.append(handle.availableData)
            for line in buffer.split(separator: 0x0A) {
                if let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any], message["id"] as? Int == id {
                    return String(decoding: line, as: UTF8.self)
                }
            }
        }
        throw CocoaError(.fileReadUnknown)
    }
}
