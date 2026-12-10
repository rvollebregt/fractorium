import AppKit
import FractoriumCore
import Observation

@MainActor
@Observable
final class FinalRenderModel {
    enum Phase: Equatable {
        case setup
        case rendering(FinalRenderProgress)
        case finished([URL])
        case failed(String)
    }

    var settings: FinalRenderSettings
    var renderAllFlames = false
    var keepAspect = true
    private(set) var phase: Phase = .setup
    private(set) var currentFlameName = ""
    private(set) var renderSummary = ""
    @ObservationIgnored private var startedAt = ContinuousClock.now

    @ObservationIgnored private var job: FinalRenderJob?
    @ObservationIgnored private let flames: [Flame]
    @ObservationIgnored private let selected: Flame
    @ObservationIgnored let presetStore: RenderPresetStore
    private(set) var presets: [RenderPreset]

    init(selected: Flame, allFlames: [Flame], presetStore: RenderPresetStore = RenderPresetStore()) {
        self.selected = selected
        flames = allFlames
        self.presetStore = presetStore
        presets = presetStore.presets
        settings = FinalRenderSettings(flame: selected)
        settings.device = EngineSetup.preferredRenderer
        if let last = presetStore.lastUsed { apply(last) }
    }

    var currentSaved: SavedRenderSettings { SavedRenderSettings(settings, keepAspect: keepAspect) }

    func apply(_ saved: SavedRenderSettings) {
        settings = saved.applied(to: settings, gpuAvailable: FractoriumEngine.gpuAvailable)
        keepAspect = saved.keepAspect
    }

    func apply(_ preset: RenderPreset) {
        apply(preset.settings)
    }

    func savePreset(named name: String) {
        presetStore.save(name, settings: currentSaved)
        presets = presetStore.presets
    }

    func deletePreset(_ preset: RenderPreset) {
        presetStore.delete(preset.name)
        presets = presetStore.presets
    }

    func rememberSettings() {
        presetStore.lastUsed = currentSaved
    }

    var flameCount: Int { flames.count }
    var aspectRatio: Double { Double(selected.width) / Double(max(selected.height, 1)) }
    var flamesToRender: [Flame] { renderAllFlames ? flames : [selected] }
    var selectedFlame: Flame { selected }

    func setWidth(_ width: Int) {
        settings.width = max(width, 1)
        if keepAspect { settings.height = max(1, Int((Double(settings.width) / aspectRatio).rounded())) }
    }

    func setHeight(_ height: Int) {
        settings.height = max(height, 1)
        if keepAspect { settings.width = max(1, Int((Double(settings.height) * aspectRatio).rounded())) }
    }

    func apply(_ preset: SizePreset?) {
        settings.width = preset?.width ?? selected.width
        settings.height = preset?.height ?? selected.height
    }

    func start(destination: URL) {
        rememberSettings()
        let outputs = renderAllFlames
            ? FinalRenderJob.outputs(for: flames, in: destination, format: settings.format)
            : [FinalRenderJob.Output(flame: selected, url: destination)]
        do {
            let job = try FinalRenderJob(settings: settings, outputs: outputs)
            self.job = job
            startedAt = .now
            phase = .rendering(FinalRenderProgress(flameIndex: 0, flameCount: outputs.count, flameFraction: 0))
            Task { await run(job, names: outputs.map(\.flame.displayName)) }
        } catch {
            phase = .failed(String(describing: error))
        }
    }

    func cancel() {
        job?.cancel()
    }

    private func run(_ job: FinalRenderJob, names: [String]) async {
        do {
            let urls = try await job.run { [weak self] progress in
                Task { @MainActor [weak self] in self?.update(progress, names: names) }
            }
            renderSummary = Self.summary(settings, elapsed: ContinuousClock.now - startedAt)
            finish(.finished(urls))
        } catch FractoriumError.cancelled {
            finish(.setup)
        } catch {
            finish(.failed(String(describing: error)))
        }
    }

    static func summary(_ settings: FinalRenderSettings, elapsed: Duration) -> String {
        let device = settings.device == .gpu ? "GPU (\(FractoriumEngine.gpuBackend.displayName))" : "CPU"
        let seconds = elapsed.formatted(.units(allowed: [.minutes, .seconds], fractionalPart: .show(length: 1)))
        return "\(settings.width) × \(settings.height) · quality \(Int(settings.quality)) · supersample \(settings.supersample) · \(settings.format.rawValue) · \(device) · \(seconds)"
    }

    private func update(_ progress: FinalRenderProgress, names: [String]) {
        guard case .rendering = phase else { return }
        phase = .rendering(progress)
        currentFlameName = names.indices.contains(progress.flameIndex) ? names[progress.flameIndex] : ""
        NSApp.dockTile.badgeLabel = "\(Int(progress.overall * 100))%"
    }

    private func finish(_ result: Phase) {
        phase = result
        job = nil
        NSApp.dockTile.badgeLabel = nil
    }
}
