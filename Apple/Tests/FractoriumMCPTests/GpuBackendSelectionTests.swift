import Foundation
import FractoriumCore
@testable import FractoriumMCPKit
import MCP
import Testing

@Suite(.serialized)
struct GpuBackendSelectionTests {
    @Test func environmentSelectsTheServerBackend() throws {
        _ = try MCPTestSupport.dispatcher()
        let original = FractoriumEngine.gpuBackend
        defer { FractoriumEngine.gpuBackend = original }
        ServerSetup.selectGpuBackend(environment: [GpuBackendPreference.environmentKey: "openCL"])
        #expect(FractoriumEngine.gpuBackend == .openCL)
        ServerSetup.selectGpuBackend(environment: [GpuBackendPreference.environmentKey: "metal"])
        #expect(FractoriumEngine.gpuBackend == .metal)
    }

    @Test func statusNamesTheGpuBackend() async throws {
        _ = try MCPTestSupport.dispatcher()
        let original = FractoriumEngine.gpuBackend
        defer { FractoriumEngine.gpuBackend = original }
        FractoriumEngine.gpuBackend = .metal
        let dispatcher = ToolDispatcher(session: FlameSession(rendererKind: .gpu))
        let status = MCPTestSupport.text(await dispatcher.call("get_status", arguments: [:]))
        #expect(status.contains("Renderer: GPU (Metal), single precision"))
    }
}
