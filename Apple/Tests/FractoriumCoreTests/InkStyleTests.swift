import CoreGraphics
import Foundation
import Testing
@testable import FractoriumCore

struct InkStyleTests {
    private func inkedFlame() throws -> Flame {
        var flame = try Fixtures.etherealPassage().fitted(within: 160)
        flame[.quality] = 20
        var style = InkPreset.etching.applied(to: flame.ink)
        style.colorSource = .glowHue
        style.paper = InkColor(hex: "#F3EAD6")
        style.exposure = 0.5
        flame.ink = style
        return flame
    }

    @Test func glowFlamesWriteNoInkAttributes() throws {
        var flame = try inkedFlame()
        var style = flame.ink
        style.enabled = false
        flame.ink = style
        #expect(flame.xml.contains("ink=") == false)
        let reloaded = try #require(try FlameFileIO.load(xml: FlameFileIO.xml(for: [flame])).first)
        #expect(reloaded.ink.enabled == false)
    }

    @Test func inkStyleSurvivesSavingAndLoading() throws {
        let flame = try inkedFlame()
        let reloaded = try FlameFileIO.load(xml: FlameFileIO.xml(for: [flame]))
        let style = try #require(reloaded.first).ink
        #expect(style.enabled)
        #expect(style.colorSource == .glowHue)
        #expect(style.paper.hex == "#F3EAD6")
        #expect(abs(style.definition - 0.9) < 0.0001)
        #expect(abs(style.exposure - 0.5) < 0.0001)
    }

    @Test func settingsAreClampedToTheirRanges() throws {
        var flame = try Fixtures.etherealPassage()
        var style = flame.ink
        style.enabled = true
        style.smoothing = 7
        style.exposure = -9
        flame.ink = style
        #expect(flame.ink.smoothing == 1)
        #expect(flame.ink.exposure == -4)
    }

    @Test func presetsSetToneButKeepColorsAndPaper() {
        var start = InkStyle()
        start.colorSource = .glowHue
        start.paper = InkColor(hex: "#F3EAD6")
        let riso = InkPreset.riso.applied(to: start)
        #expect(riso.enabled)
        #expect(riso.grain > 0)
        #expect(riso.colorSource == .glowHue)
        #expect(riso.paper == start.paper)
        #expect(InkPreset.watercolor.applied(to: riso).faint > riso.faint)
    }

    @Test func inkRenderIsOpaqueOnPaper() throws {
        let flame = try inkedFlame()
        let image = try FlameRenderer(kind: .cpu).renderFinal(flame)
        let alphas = stride(from: 3, to: image.rgba.count, by: 4).map { image.rgba[$0] }
        #expect(alphas.allSatisfy { $0 == 1 })
        let brightness = image.rgba.enumerated().filter { $0.offset % 4 != 3 }.map(\.element).reduce(0, +) / Float(image.width * image.height * 3)
        #expect(brightness > 0.25)
        #expect(brightness < 0.98)
    }

    @Test(arguments: InkStyle.ColorSource.allCases)
    func higherExposureGivesALighterImage(source: InkStyle.ColorSource) throws {
        var flame = try Fixtures.etherealPassage().fitted(within: 160)
        flame[.quality] = 20
        let lightness = try [-1.0, 1.0].map { exposure in
            var style = InkPreset.standard.applied(to: flame.ink)
            style.colorSource = source
            style.exposure = exposure
            flame.ink = style
            let image = try FlameRenderer(kind: .cpu).renderFinal(flame)
            return image.rgba.enumerated().filter { $0.offset % 4 != 3 }.map(\.element).reduce(0, +)
        }
        #expect(lightness[1] > lightness[0])
    }

    @Test func fullInkMatchesThePaletteColor() throws {
        var flame = try Fixtures.etherealPassage().fitted(within: 160)
        flame[.quality] = 40
        let ink = SIMD4<Float>(0.2, 0.4, 0.8, 1)
        flame.palette = Palette(name: "single", colors: Array(repeating: ink, count: 256))
        var style = InkPreset.standard.applied(to: flame.ink)
        style.cores = 0
        style.definition = 0
        style.paper = InkColor(hex: "#FFFFFF")
        flame.ink = style
        let image = try FlameRenderer(kind: .cpu).renderFinal(flame)
        let blues = stride(from: 2, to: image.rgba.count, by: 4).map { image.rgba[$0] }.sorted()
        let reds = stride(from: 0, to: image.rgba.count, by: 4).map { image.rgba[$0] }.sorted()
        let median = image.width * image.height / 2
        #expect(blues[median] > 0.75)
        #expect(reds[median / 10] > 0.12)
        #expect(reds[median] < 0.9)
    }

    private func lightness(_ flame: Flame) throws -> [Float] {
        try FlameRenderer(kind: .cpu).renderFinal(flame).rgba
    }

    @Test(arguments: [true, false])
    func glowBrightnessAndGammaDoNotChangeInk(autoExposure: Bool) throws {
        var flame = try inkedFlame()
        var style = flame.ink
        style.autoExposure = autoExposure
        flame.ink = style
        let reference = try lightness(flame)
        flame[.brightness] = flame[.brightness] * 3
        flame[.gamma] = 4.5
        let changed = try lightness(flame)
        let difference = zip(reference, changed).map { abs($0 - $1) }.reduce(0, +) / Float(reference.count)
        #expect(difference < 0.01)
    }

    @Test func curvesLightenInk() throws {
        var flame = try inkedFlame()
        let reference = try lightness(flame).reduce(0, +)
        _ = flame.setCurvePoints([CGPoint(x: 0, y: 0), CGPoint(x: 0.25, y: 0.6), CGPoint(x: 0.75, y: 0.95), CGPoint(x: 1, y: 1)], channel: .overall)
        #expect(try lightness(flame).reduce(0, +) > reference)
    }

    @Test func inkModeHidesTheGlowColorSliders() {
        #expect(ParameterGroup.flameGroups(inkMode: true).map(\.title) == ["Camera", "Quality & filtering"])
        #expect(ParameterGroup.flameGroups(inkMode: false).count == 3)
    }

    @Test func inkColorParsesAndFormatsHex() {
        #expect(InkColor(hex: "#0078BF").hex == "#0078BF")
        #expect(InkColor(hex: "FAF6EE").hex == "#FAF6EE")
    }
}

struct ForeignXmlTests {
    private func parameters(of xml: String) throws -> [String: Double] {
        try Fixtures.startEngine()
        let flame = try #require(try FlameFileIO.load(xml: xml).first)
        let variations = flame.xforms.flatMap(\.variations)
        return Dictionary(uniqueKeysWithValues: variations.flatMap { variation in variation.parameters.map { ("\(variation.kind.rawValue):\(variation.name):\($0.name)", $0.value) } })
    }

    @Test func prefixedVariationParametersParseFromFilesWithoutVersion() throws {
        let xml = """
        <flame name="foreign" size="200 100" center="0 0" scale="50" quality="10">
        <xform weight="1" color="0" linear="1" pre_julian="1" pre_julian_power="5" post_julian="1" post_julian_power="4" post_julian_dist="3" coefs="1 0 0 1 0 0"/>
        <palette count="1" format="RGB">FF0000</palette>
        </flame>
        """
        let values = try parameters(of: xml)
        #expect(values.contains { $0.key.hasPrefix("pre:") && $0.key.hasSuffix("power") && $0.value == 5 })
        #expect(values.contains { $0.key.hasPrefix("post:") && $0.key.hasSuffix("power") && $0.value == 4 })
        #expect(values.contains { $0.key.hasPrefix("post:") && $0.key.hasSuffix("dist") && $0.value == 3 })
    }
}
