import Foundation
import Testing
@testable import FractoriumCore

struct GpuBackendPreferenceTests {
    private let both: (GpuBackend) -> Bool = { _ in true }

    @Test func prefersMetalWithoutAStoredValue() {
        #expect(GpuBackendPreference.backend(named: nil, isAvailable: both) == .metal)
    }

    @Test func usesTheStoredBackend() {
        #expect(GpuBackendPreference.backend(named: "openCL", isAvailable: both) == .openCL)
        #expect(GpuBackendPreference.backend(named: "metal", isAvailable: both) == .metal)
    }

    @Test func ignoresUnknownNames() {
        #expect(GpuBackendPreference.backend(named: "vulkan", isAvailable: both) == .metal)
    }

    @Test func fallsBackToAnAvailableBackend() {
        #expect(GpuBackendPreference.backend(named: "metal", isAvailable: { $0 == .openCL }) == .openCL)
        #expect(GpuBackendPreference.backend(named: "openCL", isAvailable: { $0 == .metal }) == .metal)
    }

    @Test func keepsTheRequestWhenNothingIsAvailable() {
        #expect(GpuBackendPreference.backend(named: "openCL", isAvailable: { _ in false }) == .openCL)
    }

    @Test func serverEnvironmentOverridesTheAppSetting() throws {
        try Fixtures.startEngine()
        #expect(GpuBackendPreference.forServer(environment: [GpuBackendPreference.environmentKey: "openCL"], appDefaults: nil) == .openCL)
        #expect(GpuBackendPreference.forServer(environment: [:], appDefaults: nil) == .metal)
    }

    @Test func gpuRendererReportsItsBackend() throws {
        try Fixtures.startEngine()
        #expect(try FlameRenderer(kind: .gpu, backend: .metal).backend == .metal)
        #expect(try FlameRenderer(kind: .gpu, backend: .openCL).backend == .openCL)
        #expect(try FlameRenderer(kind: .cpu, backend: .metal).backend == nil)
    }

    @Test func cancelledPreviewRendererIgnoresNewFlames() async throws {
        let flame = try MetalRendererTests.testFlame(quality: 50)
        let events = ProgressRecorder()
        let preview = try PreviewRenderer(kind: .gpu, backend: .metal, maxDimension: 160) { _ in events.record(1) }
        preview.cancel()
        preview.show(flame)
        try await Task.sleep(for: .milliseconds(300))
        #expect(events.count == 0)
        #expect(preview.backend == .metal)
    }
}
