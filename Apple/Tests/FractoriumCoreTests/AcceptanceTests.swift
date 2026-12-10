import Foundation
import ImageIO
import Testing
@testable import FractoriumCore

struct AcceptanceTests {
    @Test(.enabled(if: FractoriumEngine.gpuAvailable && ProcessInfo.processInfo.environment["FRACTORIUM_ACCEPTANCE"] == "1"), .timeLimit(.minutes(20)))
    func rendersEveryExampleFlameAt4K() async throws {
        try Fixtures.startEngine()
        let flames = try FlameFileIO.load(from: TestPaths.exampleFile)
        var settings = FinalRenderSettings(flame: flames[0])
        settings.width = 3840
        settings.height = 2160
        settings.device = .gpu
        let folder = FileManager.default.temporaryDirectory.appending(path: "Fractorium4KAcceptance")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let clock = ContinuousClock()
        var urls: [URL] = []
        for (index, flame) in flames.enumerated() {
            var perFlame = settings
            perFlame.quality = flame[.quality]
            perFlame.supersample = Int(flame[.supersample])
            let started = clock.now
            let outputs = FinalRenderJob.outputs(for: [flame], in: folder, format: .png)
            let written = try await FinalRenderJob(settings: perFlame, outputs: outputs).run { _ in }
            urls += written
            print("ACCEPT \(index) \(flame.displayName) q=\(Int(perFlame.quality)) ss=\(perFlame.supersample): \(clock.now - started)")
        }
        for url in urls {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == 3840 && image.height == 2160)
        }
        #expect(urls.count == 14)
    }
}
