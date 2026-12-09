import Foundation
@testable import FractoriumMCPKit
import MCP
import Testing

struct LiveBridgeTests {
    private func socketPath() -> String {
        FileManager.default.temporaryDirectory.appending(path: "fl-\(UUID().uuidString.prefix(8)).sock").path
    }

    @Test func socketServerAnswersRequests() throws {
        let path = socketPath()
        let server = try UnixSocketServer(path: path) { data in Data(String(decoding: data, as: UTF8.self).uppercased().utf8) }
        defer { server.stop() }
        let reply = try UnixSocket.request(path: path, payload: Data("hello".utf8))
        #expect(String(decoding: reply, as: UTF8.self) == "HELLO")
    }

    @Test func socketIsPrivateToTheUser() throws {
        let path = socketPath()
        let server = try UnixSocketServer(path: path) { $0 }
        defer { server.stop() }
        let permissions = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }

    @Test func liveClientForwardsToolCalls() async throws {
        let path = socketPath()
        let dispatcher = try MCPTestSupport.dispatcher()
        let server = try UnixSocketServer(path: path, handler: LiveServerHandler.handler(for: dispatcher))
        defer { server.stop() }
        let result = await LiveClient.call(tool: "get_status", arguments: nil, socketPath: path)
        #expect(MCPTestSupport.text(try #require(result)).contains("standalone"))
    }

    @Test func liveClientFallsBackWithoutApp() async {
        #expect(await LiveClient.call(tool: "get_status", arguments: nil, socketPath: socketPath()) == nil)
        #expect(await LiveClient.call(tool: "get_status", arguments: nil, socketPath: nil) == nil)
    }

    @Test func staleSocketFileFallsBack() async throws {
        let path = socketPath()
        let server = try UnixSocketServer(path: path) { $0 }
        server.stop()
        FileManager.default.createFile(atPath: path, contents: Data())
        defer { try? FileManager.default.removeItem(atPath: path) }
        #expect(await LiveClient.call(tool: "get_status", arguments: nil, socketPath: path) == nil)
    }

    @Test func liveModeCanBeDisabledByEnvironment() {
        #expect(LiveSocket.path(environment: [LiveSocket.disableKey: "0"]) == nil)
        #expect(LiveSocket.path(environment: [LiveSocket.environmentKey: "/tmp/x.sock"]) == "/tmp/x.sock")
        #expect(LiveSocket.path(environment: [:])?.hasSuffix("Fractorium/live.sock") == true)
    }
}

struct SocketRobustnessTests {
    @Test func clientThatDisconnectsEarlyDoesNotKillTheServer() throws {
        let path = FileManager.default.temporaryDirectory.appending(path: "fl-\(UUID().uuidString.prefix(8)).sock").path
        let server = try UnixSocketServer(path: path) { _ in Data(repeating: 65, count: 4_000_000) }
        defer { server.stop() }
        #expect(UnixSocket.isListening(path: path))
        #expect(UnixSocket.isListening(path: path))
        let reply = try UnixSocket.request(path: path, payload: Data("ping".utf8))
        #expect(reply.count == 4_000_000)
    }

    @Test func nothingListensOnAMissingPath() {
        #expect(!UnixSocket.isListening(path: "/tmp/fractorium-missing-\(UUID().uuidString.prefix(6)).sock"))
    }
}
