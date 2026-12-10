import CoreGraphics
import Foundation
import FractoriumCore
import Observation

@MainActor
@Observable
final class PreviewModel {
    private(set) var image: CGImage?
    private(set) var imageSize: (width: Int, height: Int) = (0, 0)
    private(set) var progress: Double = 0
    private(set) var finished = false
    private(set) var errorMessage: String?
    private(set) var deviceDescription = ""

    @ObservationIgnored private var renderer: PreviewRenderer?
    @ObservationIgnored private var configuration: PreviewConfiguration?
    @ObservationIgnored private var lastFlame: Flame?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored nonisolated(unsafe) private var settingsObserver: (any NSObjectProtocol)?

    init() {
        settingsObserver = NotificationCenter.default.addObserver(forName: AppSettings.rendererSettingsChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rendererSettingsChanged() }
        }
    }

    deinit {
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
    }

    var activeConfiguration: PreviewConfiguration? { configuration }

    func show(_ flame: Flame, impact: RenderImpact = .fullRender) {
        lastFlame = flame
        guard let renderer = rendererOrNil() else { return }
        finished = false
        renderer.show(flame, impact: impact)
    }

    private func rendererSettingsChanged() {
        guard let lastFlame else { return }
        show(lastFlame)
    }

    private func rendererOrNil() -> PreviewRenderer? {
        let wanted = PreviewConfiguration.current
        if let renderer, configuration == wanted { return renderer }
        renderer?.cancel()
        renderer = nil
        return makeRenderer(wanted)
    }

    private func makeRenderer(_ wanted: PreviewConfiguration) -> PreviewRenderer? {
        generation += 1
        let current = generation
        do {
            let created = try PreviewRenderer(kind: wanted.kind, backend: wanted.backend ?? FractoriumEngine.gpuBackend, maxDimension: wanted.maxDimension) { [weak self] event in
                Task { @MainActor [weak self] in self?.handle(event, generation: current) }
            }
            renderer = created
            configuration = wanted
            deviceDescription = Self.describe(created)
            errorMessage = nil
            return created
        } catch {
            errorMessage = String(describing: error)
            return nil
        }
    }

    private func handle(_ event: PreviewRenderer.Event, generation eventGeneration: Int) {
        guard eventGeneration == generation else { return }
        switch event {
        case .frame(let pass):
            image = try? pass.image.cgImage()
            imageSize = (pass.image.width, pass.image.height)
            progress = pass.progress
            finished = pass.finished
            errorMessage = nil
        case .failed(let message):
            errorMessage = message
        }
    }

    private static func describe(_ renderer: PreviewRenderer) -> String {
        let precision = renderer.usesDoublePrecision ? "Double precision" : "Single precision"
        let device = renderer.backend.map { "GPU · \(renderer.deviceName) · \($0.displayName)" } ?? "CPU"
        return "\(device) · \(precision)"
    }
}

struct PreviewConfiguration: Equatable {
    let kind: FlameRenderer.Kind
    let backend: GpuBackend?
    let maxDimension: Int

    @MainActor static var current: PreviewConfiguration {
        let kind = EngineSetup.preferredRenderer
        return PreviewConfiguration(kind: kind, backend: kind == .gpu ? FractoriumEngine.gpuBackend : nil, maxDimension: AppSettings.previewMaxDimension)
    }
}
