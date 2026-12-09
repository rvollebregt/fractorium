import Foundation
import MCP

public enum LiveSocket {
    public static let environmentKey = "FRACTORIUM_LIVE_SOCKET"
    public static let disableKey = "FRACTORIUM_LIVE"

    public static var defaultPath: String {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support.appending(path: "Fractorium/live.sock").path
    }

    public static func path(environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        guard environment[disableKey] != "0" else { return nil }
        return environment[environmentKey] ?? defaultPath
    }
}

public struct LiveRequest: Codable, Sendable {
    public let tool: String
    public let arguments: [String: Value]?

    public init(tool: String, arguments: [String: Value]?) {
        self.tool = tool
        self.arguments = arguments
    }
}

public enum LiveClient {
    public static func call(tool: String, arguments: [String: Value]?, socketPath: String?) async -> CallTool.Result? {
        guard let socketPath, FileManager.default.fileExists(atPath: socketPath),
              let payload = try? JSONEncoder().encode(LiveRequest(tool: tool, arguments: arguments)) else { return nil }
        return await Task.detached {
            guard let response = try? UnixSocket.request(path: socketPath, payload: payload), !response.isEmpty else { return nil }
            return try? JSONDecoder().decode(CallTool.Result.self, from: response)
        }.value
    }
}

public enum LiveServerHandler {
    public static func handler(for dispatcher: ToolDispatcher) -> UnixSocketServer.Handler {
        { data in
            guard let request = try? JSONDecoder().decode(LiveRequest.self, from: data) else {
                return (try? JSONEncoder().encode(CallTool.Result(content: [.text(text: "Malformed live request.", annotations: nil, _meta: nil)], isError: true))) ?? Data()
            }
            let result = await dispatcher.call(request.tool, arguments: request.arguments)
            return (try? JSONEncoder().encode(result)) ?? Data()
        }
    }
}
