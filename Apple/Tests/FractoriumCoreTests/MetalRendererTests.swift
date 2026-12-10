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

    @Test(arguments: [GpuBackend.metal, GpuBackend.openCL])
    func inkRenderFillsEveryStrip(backend: GpuBackend) throws {
        var flame = try Self.testFlame(quality: 200)
        flame.ink = InkPreset.etching.applied(to: flame.ink)
        let image = try FlameRenderer(kind: .gpu, backend: backend).renderFinal(flame, strips: 3)
        let band = image.height / 3
        for strip in 0..<3 {
            let rows = (strip * band)..<((strip + 1) * band)
            let inked = rows.contains { row in (0..<image.width).contains { image.rgba[(row * image.width + $0) * 4] < 0.8 } }
            #expect(inked, "Strip \(strip) has no ink")
        }
    }

    static func meanShiftPerStrip(_ whole: FinalImage, _ striped: FinalImage, strips: Int) -> [Double] {
        (0..<strips).map { strip in
            let rows = (strip * whole.height / strips)..<((strip + 1) * whole.height / strips)
            let range = (rows.lowerBound * whole.width * 4)..<(rows.upperBound * whole.width * 4)
            let total = range.reduce(0.0) { $1 % 4 == 3 ? $0 : $0 + Double(whole.rgba[$1] - striped.rgba[$1]) }
            return total / Double(rows.count * whole.width * 3) * 255
        }
    }

    @Test func rotatedInkStripsShareOneExposure() throws {
        try Fixtures.startEngine()
        var flame = try FlameFileIO.load(from: TestPaths.exampleFile)[4].fitted(within: 1920)
        flame[.quality] = 300
        flame[.rotate] = 270
        flame.ink = InkPreset.etching.applied(to: flame.ink)
        let renderer = try FlameRenderer(kind: .gpu, backend: .metal)
        let shifts = Self.meanShiftPerStrip(try renderer.renderFinal(flame, strips: 1), try renderer.renderFinal(flame, strips: 3), strips: 3)
        #expect(shifts.max()! - shifts.min()! < 1, "Brightness shift per strip: \(shifts)")
        #expect(shifts.allSatisfy { abs($0) < 3 }, "Brightness shift per strip: \(shifts)")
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
