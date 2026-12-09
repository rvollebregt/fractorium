import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import FractoriumCore

final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []

    func record(_ value: Double) { lock.withLock { values.append(value) } }
    var last: Double? { lock.withLock { values.last } }
    var count: Int { lock.withLock { values.count } }
}

extension EngineTests {
    @Suite struct FinalRendering {
        private func smallFlame() throws -> Flame {
            var flame = try Fixtures.etherealPassage()
            flame.setSize(width: 160, height: 90)
            flame[.quality] = 20
            flame[.supersample] = 1
            return flame
        }

        private func brightness(_ image: FinalImage, rows: Range<Int>) -> Float {
            rows.reduce(0) { total, row in
                total + (0..<image.width).reduce(0) { $0 + image.rgba[(row * image.width + $1) * 4] }
            }
        }

        @Test func cpuFinalRenderReportsProgressToCompletion() throws {
            let recorder = ProgressRecorder()
            let image = try FlameRenderer(kind: .cpu).renderFinal(try smallFlame()) { recorder.record($0) }
            #expect(image.width == 160 && image.height == 90)
            #expect(image.rgba.count == 160 * 90 * 4)
            #expect(recorder.last == 1)
        }

        @Test func stripsProduceAFullImage() throws {
            let image = try FlameRenderer(kind: .cpu).renderFinal(try smallFlame(), strips: 3)
            #expect(image.height == 90)
            #expect(brightness(image, rows: 0..<30) > 0)
            #expect(brightness(image, rows: 60..<90) > 0)
        }

        @Test(.enabled(if: FractoriumEngine.gpuAvailable))
        func gpuFinalRenderMatchesRequestedSize() throws {
            let image = try FlameRenderer(kind: .gpu).renderFinal(try smallFlame())
            #expect(image.width == 160 && image.height == 90)
        }

        @Test func batchWritesEveryFlameAndItsXml() async throws {
            let folder = TestPaths.temporaryFile("batch")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let flame = try smallFlame()
            var settings = FinalRenderSettings(flame: flame)
            settings.device = .cpu
            settings.saveFlameXML = true
            let outputs = FinalRenderJob.outputs(for: [flame, flame], in: folder, format: .png)
            let urls = try await FinalRenderJob(settings: settings, outputs: outputs).run { _ in }
            #expect(urls.count == 2)
            #expect(Set(urls.map(\.lastPathComponent)).count == 2)
            #expect(urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
            #expect(FileManager.default.fileExists(atPath: urls[0].deletingPathExtension().appendingPathExtension("flame").path))
        }

        @Test func cancelledJobThrows() async throws {
            let flame = try smallFlame()
            var settings = FinalRenderSettings(flame: flame)
            settings.device = .cpu
            let job = try FinalRenderJob(settings: settings, outputs: FinalRenderJob.outputs(for: [flame], in: FileManager.default.temporaryDirectory, format: .png))
            job.cancel()
            await #expect(throws: FractoriumError.cancelled) { _ = try await job.run { _ in } }
        }
    }
}

struct ImageExportTests {
    private let image = FinalImage(width: 4, height: 2, rgba: (0..<32).map { index in index % 4 == 3 ? 0.5 : Float(index) / 32 })

    private func written(_ format: ImageFormat, transparent: Bool = false) throws -> CGImage {
        let url = TestPaths.temporaryFile("export.\(format.fileExtension)")
        defer { try? FileManager.default.removeItem(at: url) }
        try ImageExporter.write(image, format: format, transparent: transparent, to: url)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    @Test(arguments: ImageFormat.allCases)
    func writesEveryFormatAtFullSize(format: ImageFormat) throws {
        let result = try written(format)
        #expect(result.width == 4 && result.height == 2)
    }

    @Test func png16KeepsSixteenBits() throws {
        #expect(try written(.png16).bitsPerComponent == 16)
    }

    @Test func exrKeepsFloatingPoint() throws {
        #expect(try written(.exr).bitsPerComponent >= 16)
    }

    @Test func transparentPngHasAlpha() throws {
        let alpha = try written(.png, transparent: true).alphaInfo
        #expect(alpha != .none && alpha != .noneSkipLast && alpha != .noneSkipFirst)
    }

    @Test func opaquePngHasNoAlpha() throws {
        let alpha = try written(.png).alphaInfo
        #expect(alpha == .none || alpha == .noneSkipLast || alpha == .noneSkipFirst)
    }
}

struct FinalRenderSettingsTests {
    @Test func fileNamesAreCleanAndUnique() throws {
        try Fixtures.startEngine()
        var flame = try Fixtures.etherealPassage()
        flame.name = "a/b:c"
        let first = FinalRenderSettings.fileName(for: flame, format: .jpeg)
        #expect(first == "a-b-c.jpg")
        #expect(FinalRenderSettings.fileName(for: flame, format: .jpeg, taken: [first]) == "a-b-c 2.jpg")
    }

    @Test func preparedFlameUsesSettings() throws {
        var settings = FinalRenderSettings(flame: try Fixtures.etherealPassage())
        settings.width = 640
        settings.height = 360
        settings.quality = 50
        settings.supersample = 3
        let prepared = settings.prepared(try Fixtures.etherealPassage())
        #expect(prepared.width == 640 && prepared.height == 360)
        #expect(prepared[.quality] == 50 && prepared[.supersample] == 3)
        #expect(settings.estimatedMemoryBytes == 640 * 360 * 9 * 32)
    }

    @Test func progressCombinesFlames() {
        #expect(FinalRenderProgress(flameIndex: 1, flameCount: 4, flameFraction: 0.5).overall == 0.375)
        #expect(FinalRenderProgress(flameIndex: 0, flameCount: 0, flameFraction: 1).overall == 0)
    }

    @Test func presetsHaveDistinctNames() {
        #expect(Set(SizePreset.all.map(\.name)).count == SizePreset.all.count)
    }
}
