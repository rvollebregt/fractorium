import Foundation
import ImageIO
import Testing
@testable import FractoriumCore

@Suite(.serialized)
struct EngineTests {
    @Suite struct Engine {
        @Test func startsWithBundledPalettes() throws {
            try Fixtures.startEngine()
        }

        @Test func startingTwiceSucceeds() throws {
            try Fixtures.startEngine()
            try Fixtures.startEngine()
        }

        @Test func throwsForMissingPaletteFile() throws {
            #expect(throws: FractoriumError.self) {
                try FractoriumEngine.start(paletteFile: TestPaths.temporaryFile("missing.xml"))
            }
        }
    }

    @Suite struct FileLoading {
        @Test func loadsAllFlamesFromExampleFile() throws {
            try Fixtures.startEngine()
            let flames = try FlameFileIO.load(from: TestPaths.exampleFile)
            #expect(flames.count == 14)
        }

        @Test func readsFlameStructure() throws {
            let flame = try Fixtures.etherealPassage()
            #expect(flame.name == "Ethereal_passage_by_b33rheart")
            #expect(flame.xformCount == 3)
            #expect(flame.hasFinalXform)
            #expect(flame.width == 1280)
            #expect(flame.height == 720)
        }

        @Test func readsFlameParameters() throws {
            let flame = try Fixtures.etherealPassage()
            #expect(flame[.brightness] == 9.6)
            #expect(flame[.gamma] == 1.85)
            #expect(flame[.supersample] == 2)
        }

        @Test func throwsForMissingFile() throws {
            try Fixtures.startEngine()
            #expect(throws: FractoriumError.self) {
                try FlameFileIO.load(from: TestPaths.temporaryFile("missing.flame"))
            }
        }

        @Test func throwsForInvalidXml() throws {
            try Fixtures.startEngine()
            #expect(throws: FractoriumError.self) {
                try FlameFileIO.load(xml: "<notaflame/>")
            }
        }

        @Test func savedFileLoadsBackWithSameValues() throws {
            var flame = try Fixtures.etherealPassage()
            flame[.brightness] = 3.25
            let url = TestPaths.temporaryFile("saved.flame")
            defer { try? FileManager.default.removeItem(at: url) }
            try FlameFileIO.save([flame], to: url)
            let reloaded = try FlameFileIO.load(from: url)
            #expect(reloaded.count == 1)
            #expect(reloaded[0].name == flame.name)
            #expect(reloaded[0][.brightness] == 3.25)
        }

        @Test func xmlRoundTripKeepsStructure() throws {
            let flame = try Fixtures.etherealPassage()
            let reloaded = try FlameFileIO.load(xml: flame.xml)[0]
            #expect(reloaded.xformCount == flame.xformCount)
            #expect(reloaded.hasFinalXform == flame.hasFinalXform)
            #expect(reloaded[.vibrancy] == flame[.vibrancy])
        }
    }

    @Suite struct FlameEditing {
        @Test(arguments: FlameParameter.allCases)
        func parameterRoundTrips(parameter: FlameParameter) throws {
            var flame = try Fixtures.etherealPassage()
            flame[parameter] = 3
            #expect(flame[parameter] == 3)
        }

        @Test func supersampleIsAtLeastOne() throws {
            var flame = try Fixtures.etherealPassage()
            flame[.supersample] = 0
            #expect(flame[.supersample] == 1)
        }

        @Test func copiesAreIndependent() throws {
            let original = try Fixtures.etherealPassage()
            var copy = original
            copy[.gamma] = 4
            copy.name = "Copy"
            #expect(original[.gamma] == 1.85)
            #expect(original.name == "Ethereal_passage_by_b33rheart")
        }

        @Test func renamingIsWrittenToXml() throws {
            var flame = try Fixtures.etherealPassage()
            flame.name = "Renamed flame"
            #expect(flame.xml.contains("name=\"Renamed flame\""))
        }

        @Test func setSizeChangesDimensions() throws {
            var flame = try Fixtures.etherealPassage()
            flame.setSize(width: 320, height: 180)
            #expect(flame.width == 320)
            #expect(flame.height == 180)
        }
    }

    @Suite struct Rendering {
        @Test func cpuRendererUsesDoublePrecision() throws {
            try Fixtures.startEngine()
            let renderer = try FlameRenderer(kind: .cpu)
            #expect(renderer.usesDoublePrecision)
            #expect(renderer.deviceName == "CPU")
        }

        @Test func cpuRendersAtRequestedSize() throws {
            var flame = try Fixtures.etherealPassage()
            flame.setSize(width: 160, height: 90)
            flame[.quality] = 20
            let image = try FlameRenderer(kind: .cpu).render(flame)
            #expect(image.width == 160)
            #expect(image.height == 90)
            #expect(image.rgba.count == 160 * 90 * 4)
            #expect(image.hasVisibleContent)
        }

        @Test(.enabled(if: FractoriumEngine.gpuAvailable))
        func gpuRendererUsesSinglePrecision() throws {
            try Fixtures.startEngine()
            let renderer = try FlameRenderer(kind: .gpu)
            #expect(!renderer.usesDoublePrecision)
            #expect(!renderer.deviceName.isEmpty)
        }

        @Test(.enabled(if: FractoriumEngine.gpuAvailable))
        func gpuRendersExampleFlameToPNGAtFullSize() throws {
            let flame = try Fixtures.etherealPassage()
            let image = try FlameRenderer(kind: .gpu).render(flame)
            let url = TestPaths.temporaryFile("ethereal.png")
            defer { try? FileManager.default.removeItem(at: url) }
            try image.writePNG(to: url)
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let written = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(written.width == 1280)
            #expect(written.height == 720)
            #expect(image.hasVisibleContent)
        }
    }
}
