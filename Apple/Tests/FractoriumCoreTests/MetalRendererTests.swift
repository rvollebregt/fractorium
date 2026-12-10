import Foundation
import Testing
@testable import FractoriumCore

@Suite(.serialized)
struct MetalRendererTests {
    static func testFlame(index: Int = 4, quality: Double = 800) throws -> Flame {
        try Fixtures.startEngine()
        var flame = try FlameFileIO.load(from: TestPaths.exampleFile)[index].fitted(within: 320)
        flame[.quality] = quality
        return flame
    }

    static func meanAbsoluteDifference(_ first: RenderedImage, _ second: RenderedImage) -> Double {
        let total = zip(first.rgba, second.rgba).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return Double(total) / Double(max(first.rgba.count, 1))
    }

    @Test func metalBackendIsAvailable() throws {
        try Fixtures.startEngine()
        #expect(FractoriumEngine.isAvailable(.metal))
    }

    @Test func createsRendererOnTheMetalDevice() throws {
        try Fixtures.startEngine()
        let renderer = try FlameRenderer(kind: .gpu, backend: .metal)
        #expect(renderer.deviceName.contains("Apple"))
    }

    @Test func rendersAnExampleFlame() throws {
        let flame = try Self.testFlame()
        let image = try FlameRenderer(kind: .gpu, backend: .metal).render(flame)
        #expect(image.width == flame.width)
        #expect(image.height == flame.height)
        #expect(image.hasVisibleContent)
    }

    @Test(arguments: [0, 4, 9])
    func matchesTheOpenCLRender(index: Int) throws {
        let flame = try Self.testFlame(index: index)
        let openCL = try FlameRenderer(kind: .gpu, backend: .openCL)
        let reference = try openCL.render(flame)
        let openCLRepeat = try openCL.render(flame)
        let metal = try FlameRenderer(kind: .gpu, backend: .metal).render(flame)
        let noise = Self.meanAbsoluteDifference(reference, openCLRepeat)
        let difference = Self.meanAbsoluteDifference(reference, metal)
        #expect(difference <= noise * 1.5 + 0.5, "Metal differs by \(difference), OpenCL run-to-run noise is \(noise)")
    }

    @Test func defaultBackendFollowsTheEngineSetting() throws {
        try Fixtures.startEngine()
        let original = FractoriumEngine.gpuBackend
        defer { FractoriumEngine.gpuBackend = original }
        FractoriumEngine.gpuBackend = .metal
        #expect(FractoriumEngine.gpuBackend == .metal)
        FractoriumEngine.gpuBackend = .openCL
        #expect(FractoriumEngine.gpuBackend == .openCL)
    }
}
