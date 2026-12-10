import Foundation
import Testing
@testable import FractoriumCore

struct RenderPresetTests {
    private func store() -> RenderPresetStore {
        RenderPresetStore(defaults: InMemoryPresetStorage())
    }

    private func settings() throws -> FinalRenderSettings {
        var settings = FinalRenderSettings(flame: try Fixtures.etherealPassage())
        settings.width = 1920
        settings.height = 1080
        settings.quality = 2500
        settings.supersample = 2
        settings.format = .png16
        settings.transparent = true
        settings.device = .cpu
        return settings
    }

    @Test func savedSettingsRoundTrip() throws {
        let original = try settings()
        let saved = SavedRenderSettings(original, keepAspect: false)
        let restored = saved.applied(to: FinalRenderSettings(flame: try Fixtures.etherealPassage()), gpuAvailable: true)
        #expect(restored == original)
        #expect(saved.summary == "1920 × 1080 · quality 2500 · supersample 2 · PNG 16-bit · CPU")
    }

    @Test func gpuFallsBackToCpuWhenUnavailable() throws {
        var original = try settings()
        original.device = .gpu
        let restored = SavedRenderSettings(original, keepAspect: true).applied(to: original, gpuAvailable: false)
        #expect(restored.device == .cpu)
    }

    @Test func savingTheSameNameReplacesThePreset() throws {
        let store = store()
        let saved = SavedRenderSettings(try settings(), keepAspect: true)
        store.save("Print", settings: saved)
        var bigger = saved
        bigger.width = 7680
        store.save("Print", settings: bigger)
        store.save("Avatar", settings: saved)
        #expect(store.presets.map(\.name) == ["Avatar", "Print"])
        #expect(store.presets.first { $0.name == "Print" }?.settings.width == 7680)
    }

    @Test func emptyNamesAreIgnoredAndDeleteRemoves() throws {
        let store = store()
        let saved = SavedRenderSettings(try settings(), keepAspect: true)
        #expect(store.save("   ", settings: saved) == nil)
        store.save("A", settings: saved)
        store.delete("A")
        #expect(store.presets.isEmpty)
    }

    @Test func lastUsedIsStoredAndCleared() throws {
        let store = store()
        let saved = SavedRenderSettings(try settings(), keepAspect: true)
        store.lastUsed = saved
        #expect(store.lastUsed == saved)
        store.lastUsed = nil
        #expect(store.lastUsed == nil)
    }
}
