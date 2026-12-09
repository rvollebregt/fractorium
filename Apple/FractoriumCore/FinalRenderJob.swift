import Foundation

public struct FinalRenderProgress: Equatable, Sendable {
    public let flameIndex: Int
    public let flameCount: Int
    public let flameFraction: Double

    public init(flameIndex: Int, flameCount: Int, flameFraction: Double) {
        self.flameIndex = flameIndex
        self.flameCount = flameCount
        self.flameFraction = flameFraction
    }

    public var overall: Double {
        guard flameCount > 0 else { return 0 }
        return min(1, (Double(flameIndex) + flameFraction) / Double(flameCount))
    }
}

public final class FinalRenderJob: @unchecked Sendable {
    public struct Output: Sendable {
        public let flame: Flame
        public let url: URL

        public init(flame: Flame, url: URL) {
            self.flame = flame
            self.url = url
        }
    }

    private let renderer: FlameRenderer
    private let settings: FinalRenderSettings
    private let outputs: [Output]
    private let lock = NSLock()
    private var isCancelled = false

    public init(settings: FinalRenderSettings, outputs: [Output]) throws {
        renderer = try FlameRenderer(kind: settings.device)
        self.settings = settings
        self.outputs = outputs
    }

    public var deviceName: String { renderer.deviceName }

    public static func outputs(for flames: [Flame], in folder: URL, format: ImageFormat) -> [Output] {
        var taken = Set<String>()
        return flames.map { flame in
            let name = FinalRenderSettings.fileName(for: flame, format: format, taken: taken)
            taken.insert(name)
            return Output(flame: flame, url: folder.appending(path: name))
        }
    }

    public func run(onProgress: @escaping @Sendable (FinalRenderProgress) -> Void) async throws -> [URL] {
        try await withCheckedThrowingContinuation { continuation in
            Thread.detachNewThread {
                continuation.resume(with: Result { try self.renderAll(onProgress: onProgress) })
            }
        }
    }

    public func cancel() {
        lock.withLock { isCancelled = true }
        renderer.abort()
    }

    private var cancelled: Bool {
        lock.withLock { isCancelled }
    }

    private func renderAll(onProgress: @escaping @Sendable (FinalRenderProgress) -> Void) throws -> [URL] {
        try outputs.enumerated().map { index, output in
            guard !cancelled else { throw FractoriumError.cancelled }
            try render(output, index: index, onProgress: onProgress)
            return output.url
        }
    }

    private func render(_ output: Output, index: Int, onProgress: @escaping @Sendable (FinalRenderProgress) -> Void) throws {
        let flame = settings.prepared(output.flame)
        let count = outputs.count
        do {
            let image = try renderer.renderFinal(flame, earlyClip: settings.earlyClip) { fraction in
                onProgress(FinalRenderProgress(flameIndex: index, flameCount: count, flameFraction: fraction))
            }
            let paper = flame.ink.enabled ? flame.ink.paper : nil
            try ImageExporter.write(image, format: settings.format, transparent: settings.transparent, inkPaper: paper, jpegQuality: settings.jpegQuality, to: output.url)
            if settings.saveFlameXML {
                try FlameFileIO.save([flame], to: output.url.deletingPathExtension().appendingPathExtension("flame"))
            }
        } catch FractoriumError.renderFailed(let message) where message == FlameRenderer.abortedMessage || cancelled {
            throw FractoriumError.cancelled
        }
    }
}
