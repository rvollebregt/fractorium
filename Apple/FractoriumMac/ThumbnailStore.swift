import CoreGraphics
import FractoriumCore
import Observation

@MainActor
@Observable
final class ThumbnailStore {
    private(set) var images: [FlameItem.ID: CGImage] = [:]

    @ObservationIgnored private var requested: [FlameItem.ID: Int] = [:]
    @ObservationIgnored private lazy var renderer: ThumbnailRenderer? = try? ThumbnailRenderer(kind: EngineSetup.preferredRenderer)

    func request(_ item: FlameItem) async {
        let version = item.flame.xml.hashValue
        guard requested[item.id] != version, let renderer else { return }
        requested[item.id] = version
        if let image = try? await renderer.thumbnail(for: item.flame) {
            images[item.id] = image
        }
    }
}
