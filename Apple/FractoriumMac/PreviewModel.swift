import CoreGraphics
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

    func show(_ flame: Flame, impact: RenderImpact = .fullRender) {
        guard let renderer = rendererOrNil() else { return }
        finished = false
        renderer.show(flame, impact: impact)
    }

    private func rendererOrNil() -> PreviewRenderer? {
        if let renderer { return renderer }
        do {
            let created = try PreviewRenderer(kind: EngineSetup.preferredRenderer, maxDimension: AppSettings.previewMaxDimension) { [weak self] event in
                Task { @MainActor [weak self] in self?.handle(event) }
            }
            renderer = created
            deviceDescription = Self.describe(created)
            return created
        } catch {
            errorMessage = String(describing: error)
            return nil
        }
    }

    private func handle(_ event: PreviewRenderer.Event) {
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
        let device = renderer.deviceName == "CPU" ? "CPU" : "GPU · \(renderer.deviceName)"
        return "\(device) · \(precision)"
    }
}
