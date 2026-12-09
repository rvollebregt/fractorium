import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

@MainActor
struct FinalRenderModelTests {
    static func isolatedStore() -> RenderPresetStore {
        RenderPresetStore(defaults: InMemoryPresetStorage())
    }

    private func model(store: RenderPresetStore = FinalRenderModelTests.isolatedStore()) throws -> FinalRenderModel {
        try EngineSetup.start()
        let flames = try FlameFileIO.load(from: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Apple/Tests/Fixtures/b33rheart_examples.flame"))
        return FinalRenderModel(selected: flames[4], allFlames: flames, presetStore: store)
    }

    @Test func startsWithTheFlameSettings() throws {
        let model = try model()
        #expect(model.settings.width == 1280 && model.settings.height == 720)
        #expect(model.settings.quality == 1000)
        #expect(model.phase == .setup)
    }

    @Test func keepAspectScalesTheOtherSide() throws {
        let model = try model()
        model.setWidth(3840)
        #expect(model.settings.height == 2160)
        model.keepAspect = false
        model.setHeight(1000)
        #expect(model.settings.width == 3840)
    }

    @Test func presetsAndOriginalSetSize() throws {
        let model = try model()
        model.apply(SizePreset.all.first { $0.name == "Square 2048" })
        #expect(model.settings.width == 2048 && model.settings.height == 2048)
        model.apply(nil)
        #expect(model.settings.width == 1280)
    }

    @Test func renderAllSwitchesTheFlameList() throws {
        let model = try model()
        #expect(model.flamesToRender.count == 1)
        model.renderAllFlames = true
        #expect(model.flamesToRender.count == 14)
    }

    @Test func reopeningRestoresTheLastUsedSettings() throws {
        let store = FinalRenderModelTests.isolatedStore()
        let first = try model(store: store)
        first.setWidth(3840)
        first.settings.quality = 4000
        first.settings.supersample = 3
        first.settings.format = .jpeg
        first.keepAspect = false
        first.rememberSettings()
        let second = try model(store: store)
        #expect(second.settings.width == 3840 && second.settings.quality == 4000 && second.settings.supersample == 3)
        #expect(second.settings.format == .jpeg)
        #expect(second.keepAspect == false)
    }

    @Test func presetsCanBeSavedAppliedAndDeleted() throws {
        let store = FinalRenderModelTests.isolatedStore()
        let renderModel = try model(store: store)
        renderModel.setWidth(2560)
        renderModel.settings.quality = 3000
        renderModel.savePreset(named: "  Wallpaper  ")
        #expect(renderModel.presets.map { $0.name } == ["Wallpaper"])
        renderModel.setWidth(640)
        renderModel.settings.quality = 100
        renderModel.apply(renderModel.presets[0])
        #expect(renderModel.settings.width == 2560 && renderModel.settings.quality == 3000)
        renderModel.deletePreset(renderModel.presets[0])
        #expect(renderModel.presets.isEmpty)
        #expect(store.presets.isEmpty)
    }
}

@MainActor
struct FinalRenderSummaryTests {
    @Test func summaryStatesWhatWasRendered() throws {
        try EngineSetup.start()
        var settings = FinalRenderSettings(flame: FlameTools.random(width: 100, height: 50))
        settings.width = 2560
        settings.height = 1440
        settings.quality = 5000
        settings.supersample = 2
        settings.device = .gpu
        let summary = FinalRenderModel.summary(settings, elapsed: .seconds(21.8))
        #expect(summary.contains("2560 × 1440"))
        #expect(summary.contains("quality 5000"))
        #expect(summary.contains("supersample 2"))
        #expect(summary.contains("GPU"))
    }

    @Test func finishedRenderRecordsTheSummary() async throws {
        try EngineSetup.start()
        var flame = FlameTools.random(width: 160, height: 90)
        flame[.quality] = 30
        let model = FinalRenderModel(selected: flame, allFlames: [flame], presetStore: FinalRenderModelTests.isolatedStore())
        model.settings.device = .cpu
        model.settings.quality = 40
        let url = FileManager.default.temporaryDirectory.appending(path: "summary-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        model.start(destination: url)
        for _ in 0..<200 where model.renderSummary.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        #expect(model.renderSummary.contains("quality 40"))
        #expect(FileManager.default.fileExists(atPath: url.path))
    }
}
