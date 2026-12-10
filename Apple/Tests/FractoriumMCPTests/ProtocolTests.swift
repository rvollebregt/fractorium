import Foundation
import Testing

final class MCPServerProcess: @unchecked Sendable {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let lock = NSLock()
    private var buffer = Data()

    init(executable: URL) throws {
        process.executableURL = executable
        process.environment = ProcessInfo.processInfo.environment.merging(["FRACTORIUM_LIVE": "0"]) { $1 }
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            self?.lock.withLock { self?.buffer.append(data) }
        }
        try process.run()
    }

    func send(_ message: [String: Any]) throws {
        var data = try JSONSerialization.data(withJSONObject: message)
        data.append(0x0A)
        input.fileHandleForWriting.write(data)
    }

    func response(id: Int, timeout: TimeInterval = 60) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let message = takeMessage(id: id) { return message }
            Thread.sleep(forTimeInterval: 0.05)
        }
        throw CocoaError(.fileReadUnknown)
    }

    func request(_ id: Int, _ method: String, _ params: [String: Any] = [:]) throws -> [String: Any] {
        try send(["jsonrpc": "2.0", "id": id, "method": method, "params": params])
        return try response(id: id)
    }

    private func takeMessage(id: Int) -> [String: Any]? {
        lock.withLock {
            let lines = buffer.split(separator: 0x0A, omittingEmptySubsequences: true)
            for line in lines {
                if let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any], message["id"] as? Int == id {
                    return message
                }
            }
            return nil
        }
    }

    func stop() {
        process.terminate()
    }
}

struct ProtocolTests {
    private static let server = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "build/Build/Products/Debug/Fractorium.app/Contents/MacOS/fractorium-mcp")

    private func content(_ response: [String: Any]) -> [[String: Any]] {
        (response["result"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
    }

    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server.path)))
    func bundledServerSpeaksMCPOverStdio() throws {
        let process = try MCPServerProcess(executable: Self.server)
        defer { process.stop() }
        let initialize = try process.request(1, "initialize", ["protocolVersion": "2025-06-18", "capabilities": [:], "clientInfo": ["name": "tests", "version": "1"]])
        #expect(((initialize["result"] as? [String: Any])?["serverInfo"] as? [String: Any])?["name"] as? String == "fractorium")
        try process.send(["jsonrpc": "2.0", "method": "notifications/initialized"])
        let tools = try process.request(2, "tools/list")
        #expect(((tools["result"] as? [String: Any])?["tools"] as? [Any])?.count == 28)
        let opened = try process.request(3, "tools/call", ["name": "open_file", "arguments": ["path": MCPTestSupport.examples.path]])
        #expect((content(opened).first?["text"] as? String)?.contains("doc1") == true)
        let preview = try process.request(4, "tools/call", ["name": "render_preview", "arguments": ["document": "doc1", "flame": 4, "maxSize": 256, "quality": 20]])
        #expect(content(preview).contains { $0["type"] as? String == "image" && $0["mimeType"] as? String == "image/jpeg" })
    }
}
