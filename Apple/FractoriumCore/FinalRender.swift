import CoreGraphics
import CxxStdlib
import EmberKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageFormat: String, CaseIterable, Sendable {
    case png = "PNG"
    case png16 = "PNG 16-bit"
    case jpeg = "JPEG"
    case exr = "EXR"

    public var fileExtension: String {
        switch self {
        case .png, .png16: "png"
        case .jpeg: "jpg"
        case .exr: "exr"
        }
    }

    var typeIdentifier: CFString {
        switch self {
        case .png, .png16: UTType.png.identifier as CFString
        case .jpeg: UTType.jpeg.identifier as CFString
        case .exr: UTType.exr.identifier as CFString
        }
    }

    public var supportsTransparency: Bool { self != .jpeg }
}

public struct FinalImage: Sendable {
    public let width: Int
    public let height: Int
    public let rgba: [Float]
}

public struct SizePreset: Identifiable, Hashable, Sendable {
    public let name: String
    public let width: Int
    public let height: Int

    public var id: String { name }

    public static let all = [
        SizePreset(name: "1080p", width: 1920, height: 1080),
        SizePreset(name: "1440p", width: 2560, height: 1440),
        SizePreset(name: "4K UHD", width: 3840, height: 2160),
        SizePreset(name: "Square 2048", width: 2048, height: 2048),
        SizePreset(name: "Square 4096", width: 4096, height: 4096)
    ]
}

public struct FinalRenderSettings: Equatable, Sendable {
    public var width: Int
    public var height: Int
    public var quality: Double
    public var supersample: Int
    public var format: ImageFormat = .png
    public var transparent = false
    public var earlyClip = false
    public var saveFlameXML = false
    public var device: FlameRenderer.Kind = .gpu
    public var jpegQuality = 0.95

    public init(flame: Flame) {
        width = flame.width
        height = flame.height
        quality = flame[.quality]
        supersample = Int(flame[.supersample])
    }

    public func prepared(_ flame: Flame) -> Flame {
        var result = flame
        result.setSize(width: width, height: height)
        result[.quality] = quality
        result[.supersample] = Double(supersample)
        return result
    }

    public var estimatedMemoryBytes: Int {
        width * height * supersample * supersample * 32
    }

    public static func fileName(for flame: Flame, format: ImageFormat, taken: Set<String> = []) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = flame.displayName.components(separatedBy: invalid).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        let base = cleaned.isEmpty ? "Flame" : cleaned
        var candidate = "\(base).\(format.fileExtension)"
        var counter = 2
        while taken.contains(candidate) {
            candidate = "\(base) \(counter).\(format.fileExtension)"
            counter += 1
        }
        return candidate
    }
}

extension FlameRenderer.Kind: Equatable {}

extension FlameRenderer {
    public func renderFinal(_ flame: Flame, earlyClip: Bool = false, strips: Int = 0, onProgress: @escaping @Sendable (Double) -> Void = { _ in }) throws -> FinalImage {
        var options = ek.FinalRenderOptions()
        options.earlyClip = earlyClip
        options.strips = Int32(strips)
        let poller = ProgressPoller(renderer: self, onProgress: onProgress)
        poller.start()
        defer { poller.stop() }
        let result = renderFinalNative(flame, options: options)
        guard result.ok else {
            throw FractoriumError.renderFailed(String(result.message))
        }
        var values = [Float](repeating: 0, count: Int(result.image.valueCount()))
        values.withUnsafeMutableBufferPointer { result.image.copyValues($0.baseAddress!) }
        return FinalImage(width: Int(result.image.width), height: Int(result.image.height), rgba: values)
    }
}

final class ProgressPoller: @unchecked Sendable {
    private let renderer: FlameRenderer
    private let onProgress: @Sendable (Double) -> Void
    private let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "org.fractorium.progress"))

    init(renderer: FlameRenderer, onProgress: @escaping @Sendable (Double) -> Void) {
        self.renderer = renderer
        self.onProgress = onProgress
    }

    func start() {
        timer.schedule(deadline: .now(), repeating: .milliseconds(100))
        timer.setEventHandler { [renderer, onProgress] in onProgress(renderer.finalProgress) }
        timer.resume()
    }

    func stop() {
        timer.cancel()
        onProgress(renderer.finalProgress)
    }
}
