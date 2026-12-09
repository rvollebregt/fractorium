import CoreGraphics
import Foundation

public final class ThumbnailRenderer: @unchecked Sendable {
    private let renderer: FlameRenderer
    private let maxDimension: Int
    private let quality: Double
    private let queue = DispatchQueue(label: "org.fractorium.thumbnails", qos: .utility)

    public init(kind: FlameRenderer.Kind, maxDimension: Int = 160, quality: Double = 40) throws {
        renderer = try FlameRenderer(kind: kind)
        self.maxDimension = maxDimension
        self.quality = quality
    }

    public func thumbnail(for flame: Flame) async throws -> CGImage {
        let prepared = prepare(flame)
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try self.renderer.render(prepared).cgImage() })
            }
        }
    }

    func prepare(_ flame: Flame) -> Flame {
        var small = flame.fitted(within: maxDimension)
        small[.quality] = min(small[.quality], quality)
        small[.supersample] = 1
        return small
    }
}
