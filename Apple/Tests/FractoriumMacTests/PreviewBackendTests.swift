import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

@MainActor
@Suite(.serialized)
struct PreviewBackendTests {
    private func flame() throws -> Flame {
        try EngineSetup.start()
        var flame = FlameTools.random(width: 320, height: 180)
        flame[.quality] = 20
        return flame
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test(.enabled(if: AppSettings.preferredRenderer == .gpu))
    func previewSwitchesBackendWhenSettingsChange() async throws {
        let original = FractoriumEngine.gpuBackend
        defer { FractoriumEngine.gpuBackend = original }
        let model = PreviewModel()
        FractoriumEngine.gpuBackend = .openCL
        model.show(try flame())
        #expect(model.activeConfiguration?.backend == .openCL)
        #expect(model.deviceDescription.contains("OpenCL"))
        FractoriumEngine.gpuBackend = .metal
        NotificationCenter.default.post(name: AppSettings.rendererSettingsChanged, object: nil)
        try await waitFor { model.activeConfiguration?.backend == .metal }
        #expect(model.activeConfiguration?.backend == .metal)
        #expect(model.deviceDescription.contains("Metal"))
    }

    @Test func previewKeepsItsRendererWhileSettingsAreUnchanged() throws {
        let model = PreviewModel()
        let flame = try flame()
        model.show(flame)
        let first = model.activeConfiguration
        model.show(flame)
        #expect(model.activeConfiguration == first)
    }

    @Test func finalRenderSummaryNamesTheGpuBackend() throws {
        try EngineSetup.start()
        var settings = FinalRenderSettings(flame: try flame())
        settings.device = .gpu
        let summary = FinalRenderModel.summary(settings, elapsed: .seconds(2))
        #expect(summary.contains("GPU (\(FractoriumEngine.gpuBackend.displayName))"))
    }
}
