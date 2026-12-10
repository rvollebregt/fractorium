import Foundation
import FractoriumCore
import FractoriumMCPKit
import MCP

let executableDirectory = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
var resourceDirectories = [
    executableDirectory.appending(path: "../Resources").standardized,
    executableDirectory.appending(path: "Fractorium.app/Contents/Resources")
]
if let override = ProcessInfo.processInfo.environment["FRACTORIUM_RESOURCES"] {
    resourceDirectories.insert(URL(fileURLWithPath: override), at: 0)
}

do {
    try ServerSetup.startEngine(resourceDirectories: resourceDirectories)
    ServerSetup.selectGpuBackend()
    let kind: FlameRenderer.Kind = ProcessInfo.processInfo.environment["FRACTORIUM_DEVICE"] == "cpu" || !FractoriumEngine.gpuAvailable ? .cpu : .gpu
    let dispatcher = ToolDispatcher(session: FlameSession(rendererKind: kind))
    let server = await ServerSetup.makeServer(dispatcher: dispatcher, liveSocket: LiveSocket.path())
    try await server.start(transport: StdioTransport())
    await server.waitUntilCompleted()
} catch {
    FileHandle.standardError.write(Data("fractorium-mcp: \(error)\n".utf8))
    exit(1)
}
