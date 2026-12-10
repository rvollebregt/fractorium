import CxxStdlib
import EmberKit
import Foundation

public struct RenderPass: Sendable {
    public let image: RenderedImage
    public let progress: Double
    public let finished: Bool
}

public final class FlameRenderer: @unchecked Sendable {
    public enum Kind: Sendable {
        case gpu
        case cpu
    }

    public static let abortedMessage = "Aborted"

    private var native: ek.Renderer
    private let progressReader: ek.Renderer
    public let kind: Kind
    public let backend: GpuBackend?

    public init(kind: Kind, backend: GpuBackend = FractoriumEngine.gpuBackend) throws {
        self.kind = kind
        self.backend = kind == .gpu ? backend : nil
        native = ek.Renderer(kind == .gpu ? .gpu : .cpu, backend.native)
        progressReader = native
        guard native.isReady() else {
            throw FractoriumError.rendererUnavailable(String(native.errorReport()))
        }
    }

    public var deviceName: String { String(native.deviceName()) }
    public var usesDoublePrecision: Bool { native.usesDoublePrecision() }

    public func render(_ flame: Flame) throws -> RenderedImage {
        let result = native.render(flame.native)
        guard result.ok else {
            throw FractoriumError.renderFailed(String(result.message))
        }
        return Self.renderedImage(from: result.image)
    }

    public func setFlame(_ flame: Flame, impact: RenderImpact) {
        native.setFlame(flame.native, impact.native)
    }

    public func step(subBatches: Int) throws -> RenderPass {
        let result = native.step(Int32(subBatches))
        guard result.ok else {
            throw FractoriumError.renderFailed(String(result.message))
        }
        return RenderPass(image: Self.renderedImage(from: result.image), progress: result.progress, finished: result.finished)
    }

    public func abort() {
        native.abort()
    }

    var finalProgress: Double {
        progressReader.finalProgress()
    }

    func renderFinalNative(_ flame: Flame, options: ek.FinalRenderOptions) -> ek.FinalRenderResult {
        native.renderFinal(flame.native, options)
    }

    private static func renderedImage(from image: ek.Image) -> RenderedImage {
        var bytes = Data(count: Int(image.byteCount()))
        bytes.withUnsafeMutableBytes { buffer in
            image.copyPixels(buffer.baseAddress!.assumingMemoryBound(to: UInt8.self))
        }
        return RenderedImage(width: Int(image.width), height: Int(image.height), rgba: bytes)
    }
}
