import Foundation
import Testing
@testable import FractoriumCore

extension EngineTests {
    @Suite struct Palettes {
        @Test func readsFlamePaletteWith256Colors() throws {
            let palette = try Fixtures.etherealPassage().palette
            #expect(palette.colors.count == 256)
            let first = palette.colors[0]
            #expect(abs(first.x - Float(0xF8) / 255) < 0.01)
            #expect(abs(first.y - Float(0xA5) / 255) < 0.01)
        }

        @Test func replacingPaletteChangesFlame() throws {
            var flame = try Fixtures.etherealPassage()
            let gray = Palette(name: "Gray", colors: Array(repeating: SIMD4(0.5, 0.5, 0.5, 1), count: 256))
            flame.palette = gray
            #expect(flame.palette == gray)
        }

        @Test func paletteSurvivesXmlRoundTrip() throws {
            var flame = try Fixtures.etherealPassage()
            let ramp = Palette(name: "Ramp", colors: (0..<256).map { SIMD4(Float($0) / 255, 0, 0, 1) })
            flame.palette = ramp
            let reloaded = try FlameFileIO.load(xml: flame.xml)[0].palette
            #expect(abs(reloaded.colors[128].x - ramp.colors[128].x) < 0.01)
        }

        @Test func bundledCollectionLoads() throws {
            try Fixtures.startEngine()
            let collection = try #require(PaletteLibrary.collections().first { $0.name == "flam3-palettes.xml" })
            let palettes = PaletteLibrary.palettes(in: collection)
            #expect(palettes.count > 100)
            #expect(palettes[0].colors.count == 256)
        }

        @Test func loadsGradientFile() throws {
            try Fixtures.startEngine()
            let url = TestPaths.repositoryRoot.appending(path: "Data/tatasz_pack_01.gradient")
            try PaletteLibrary.load(file: url)
            let collection = try #require(PaletteLibrary.collections().first { $0.name == "tatasz_pack_01.gradient" })
            #expect(!PaletteLibrary.palettes(in: collection).isEmpty)
        }

        @Test func loadingMissingFileThrows() throws {
            try Fixtures.startEngine()
            #expect(throws: FractoriumError.self) {
                try PaletteLibrary.load(file: TestPaths.temporaryFile("missing.gradient"))
            }
        }

        @Test func noAdjustmentKeepsPalette() throws {
            let palette = try Fixtures.etherealPassage().palette
            #expect(PaletteAdjustment.none.applied(to: palette) == palette)
        }

        @Test func hueShiftChangesColorsButKeepsSize() throws {
            let palette = try Fixtures.etherealPassage().palette
            var adjustment = PaletteAdjustment()
            adjustment.hue = 120
            let shifted = adjustment.applied(to: palette)
            #expect(shifted.colors.count == palette.colors.count)
            #expect(shifted.colors != palette.colors)
        }

        @Test func desaturationMakesGray() throws {
            let palette = try Fixtures.etherealPassage().palette
            var adjustment = PaletteAdjustment()
            adjustment.saturation = -100
            let gray = adjustment.applied(to: palette).colors[0]
            #expect(abs(gray.x - gray.y) < 0.01)
            #expect(abs(gray.y - gray.z) < 0.01)
        }
    }
}

struct PaletteValueTests {
    private let ramp = Palette(name: "Ramp", colors: (0..<256).map { SIMD4(Float($0) / 255, 0, 0, 1) })

    @Test func colorAtPositionSamplesEnds() {
        #expect(ramp.color(at: 0).x == 0)
        #expect(ramp.color(at: 1).x == 1)
        #expect(ramp.color(at: 2).x == 1)
    }

    @Test func samplesAreEvenlySpaced() {
        let samples = ramp.samples(3)
        #expect(samples.count == 3)
        #expect(abs(samples[1].x - 128.0 / 255) < 0.01)
    }

    @Test func emptyPaletteReturnsBlack() {
        #expect(Palette(name: "", colors: []).color(at: 0.5) == SIMD4(0, 0, 0, 1))
    }

    @Test(arguments: PaletteAdjustmentField.allCases)
    func adjustmentFieldsWriteTheirValue(field: PaletteAdjustmentField) {
        var adjustment = PaletteAdjustment()
        adjustment[keyPath: field.keyPath] = 5
        #expect(adjustment[keyPath: field.keyPath] == 5)
        #expect(!adjustment.isNone)
    }

    @Test func collectionShowsFileName() {
        #expect(PaletteCollection(path: "/a/b/flam3-palettes.xml").name == "flam3-palettes.xml")
    }
}

struct PaletteStateTests {
    private let ramp = Palette(name: "Ramp", colors: (0..<256).map { SIMD4(Float($0) / 255, 0.2, 0.4, 1) })
    private let flat = Palette(name: "Flat", colors: Array(repeating: SIMD4(0.3, 0.3, 0.3, 1), count: 256))

    @Test func choosingResetsAdjustments() {
        let state = PaletteState(base: ramp).setting(.hue, to: 40).choosing(flat)
        #expect(state.base == flat)
        #expect(state.adjustment.isNone)
    }

    @Test func settingChangesOnlyThatField() {
        let state = PaletteState(base: ramp).setting(.blur, to: 3)
        #expect(state.adjustment.blur == 3)
        #expect(state.adjustment.hue == 0)
        #expect(state.base == ramp)
    }

    @Test func appliedWithoutAdjustmentIsTheBase() {
        #expect(PaletteState(base: ramp).applied == ramp)
    }
}
