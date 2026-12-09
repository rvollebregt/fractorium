import Foundation
import ImageIO
import Testing
@testable import FractoriumCore

struct TransparencyTests {
    @Test func glowColorsAreUnpremultiplied() {
        #expect(ImageExporter.unpremultiplied([0.25, 0.1, 0.05, 0.5]) == [0.5, 0.2, 0.1, 0.5])
        #expect(ImageExporter.unpremultiplied([0.2, 0.2, 0.2, 0]) == [0, 0, 0, 0])
    }

    @Test func bareInkPaperBecomesFullyTransparent() {
        let paper: [Float] = [0.95, 0.93, 0.89]
        #expect(ImageExporter.inkPixel(paper + [1], paper: paper) == [0, 0, 0, 0])
    }

    @Test func inkOverTheSamePaperReproducesTheRender() {
        let paper: [Float] = [0.95, 0.93, 0.89]
        let rendered: [Float] = [0.40, 0.30, 0.20, 1]
        let out = ImageExporter.inkPixel(rendered, paper: paper)
        let alpha = out[3]
        #expect(alpha > 0.7 && alpha < 0.85)
        for c in 0..<3 {
            #expect(abs(alpha * out[c] + (1 - alpha) * paper[c] - rendered[c]) < 1e-5)
        }
    }

    @Test func transparentInkRenderHasTransparentPaper() throws {
        var flame = try Fixtures.etherealPassage().fitted(within: 160)
        flame[.quality] = 30
        var style = InkPreset.standard.applied(to: flame.ink)
        style.paperThreshold = 0.3
        flame.ink = style
        let image = try FlameRenderer(kind: .cpu).renderFinal(flame)
        let converted = ImageExporter.straightAlpha(image, inkPaper: flame.ink.paper)
        let alphas = stride(from: 3, to: converted.rgba.count, by: 4).map { converted.rgba[$0] }
        #expect(alphas.contains { $0 < 0.01 })
        #expect(alphas.contains { $0 > 0.3 })
    }

    @Test func exportedPngKeepsTheAlphaChannel() throws {
        let image = FinalImage(width: 2, height: 1, rgba: [0.25, 0.25, 0.25, 0.5, 0, 0, 0, 0])
        let url = TestPaths.temporaryFile("alpha.png")
        defer { try? FileManager.default.removeItem(at: url) }
        try ImageExporter.write(image, format: .png, transparent: true, to: url)
        let cg = try #require(CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL, nil)!, 0, nil))
        #expect(cg.alphaInfo == .last || cg.alphaInfo == .premultipliedLast)
    }
}
