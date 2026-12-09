import CoreGraphics
import Foundation
import Testing
@testable import FractoriumCore

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

struct GradientStopsTests {
    private let black = SIMD4<Float>(0, 0, 0, 1)
    private let white = SIMD4<Float>(1, 1, 1, 1)

    private var twoStops: GradientStops {
        GradientStops(stops: [GradientStop(position: 1, color: white), GradientStop(position: 0, color: black)])
    }

    @Test func stopsAreSortedByPosition() {
        #expect(twoStops.stops.map(\.position) == [0, 1])
    }

    @Test func interpolatesLinearlyBetweenStops() {
        #expect(abs(twoStops.color(at: 0.25).x - 0.25) < 1e-6)
        #expect(twoStops.color(at: -1) == black)
        #expect(twoStops.color(at: 2) == white)
    }

    @Test func makesFullSizePalette() {
        let palette = twoStops.palette(named: "Ramp")
        #expect(palette.colors.count == 256)
        #expect(palette.colors.first == black)
        #expect(palette.colors.last == white)
        #expect(palette.name == "Ramp")
    }

    @Test func samplesStopsFromPalette() {
        let palette = twoStops.palette(named: "Ramp")
        let stops = GradientStops(palette: palette, count: 5)
        #expect(stops.stops.count == 5)
        #expect(abs(stops.stops[2].color.x - 0.5) < 0.01)
    }

    @Test func addedStopTakesInterpolatedColor() {
        var stops = twoStops
        let id = stops.addStop(at: 0.5)
        let added = stops.stops.first { $0.id == id }!
        #expect(stops.stops.count == 3)
        #expect(abs(added.color.x - 0.5) < 1e-6)
    }

    @Test func keepsAtLeastTwoStops() {
        var stops = twoStops
        let firstID = stops.stops[0].id
        let removedFirst = stops.removeStop(firstID)
        #expect(!removedFirst)
        let id = stops.addStop(at: 0.3)
        let removedAdded = stops.removeStop(id)
        #expect(removedAdded)
    }

    @Test func movingClampsAndResorts() {
        var stops = twoStops
        let middle = stops.addStop(at: 0.5)
        let first = stops.stops[0].id
        stops.moveStop(first, to: 0.75)
        #expect(stops.stops.map(\.id) == [middle, first, stops.stops[2].id])
        stops.moveStop(first, to: -3)
        #expect(stops.stops[0].id == first)
        #expect(stops.stops[0].position == 0)
    }

    @Test func distributeAndReverse() {
        var stops = twoStops
        _ = stops.addStop(at: 0.9)
        stops.distributeEvenly()
        #expect(stops.stops.map(\.position) == [0, 0.5, 1])
        stops.reverse()
        #expect(stops.stops.first?.color == white)
    }

    @Test func randomColorsAreDeterministicForSeed() {
        var first = twoStops, second = twoStops
        var generatorA = SeededGenerator(state: 7), generatorB = SeededGenerator(state: 7)
        first.randomizeColors(using: &generatorA)
        second.randomizeColors(using: &generatorB)
        #expect(first.stops.map(\.color) == second.stops.map(\.color))
    }

    @Test func randomAdjustmentStaysInModerateRanges() {
        var generator = SeededGenerator(state: 42)
        for _ in 0..<50 {
            let adjustment = PaletteAdjustment.random(using: &generator)
            #expect((-180...180).contains(adjustment.hue))
            #expect((-50...50).contains(adjustment.saturation))
            #expect(adjustment.blur == 0 && adjustment.frequency == 1)
        }
    }
}

struct CurveEditingTests {
    private let diagonal = [0.0, 0.25, 0.5, 0.75, 1.0].map { CGPoint(x: $0, y: $0) }

    @Test func endpointsKeepTheirX() {
        let moved = CurveEditing.moving(diagonal, index: 0, to: CGPoint(x: 0.4, y: 0.2))
        #expect(moved[0] == CGPoint(x: 0, y: 0.2))
    }

    @Test func innerPointsStayBetweenNeighbors() {
        let moved = CurveEditing.moving(diagonal, index: 2, to: CGPoint(x: 0.9, y: 1.5))
        #expect(abs(moved[2].x - (0.75 - CurveEditing.minimumSpacing)) < 1e-9)
        #expect(moved[2].y == 1)
    }

    @Test func diagonalIsDefault() {
        #expect(CurveEditing.isDefault(diagonal))
        #expect(!CurveEditing.isDefault(CurveEditing.moving(diagonal, index: 1, to: CGPoint(x: 0.25, y: 0.6))))
    }
}

extension EngineTests {
    @Suite struct Curves {
        @Test func readsCustomCurvesFromFile() throws {
            let flame = try Fixtures.etherealPassage()
            #expect(CurveChannel.allCases.allSatisfy { flame.curvePoints($0).count >= 2 })
            #expect(CurveChannel.allCases.contains { !CurveEditing.isDefault(flame.curvePoints($0)) })
        }

        @Test func resettingAllMakesEveryChannelDiagonal() throws {
            var flame = try Fixtures.etherealPassage()
            flame.resetCurves()
            for channel in CurveChannel.allCases {
                #expect(flame.curvePoints(channel).count == 5)
                #expect(CurveEditing.isDefault(flame.curvePoints(channel)))
            }
        }

        @Test func setsAndResetsCurve() throws {
            var flame = try Fixtures.etherealPassage()
            let bent = [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0.8), CGPoint(x: 1, y: 1)]
            let applied = flame.setCurvePoints(bent, channel: .red)
            #expect(applied)
            #expect(flame.curvePoints(.red).count == 3)
            #expect(abs(flame.curvePoints(.red)[1].y - 0.8) < 1e-6)
            flame.resetCurves(.red)
            #expect(CurveEditing.isDefault(flame.curvePoints(.red)))
        }

        @Test func rejectsTooFewPoints() throws {
            var flame = try Fixtures.etherealPassage()
            let applied = flame.setCurvePoints([CGPoint(x: 0, y: 0)], channel: .green)
            #expect(!applied)
        }
    }
}
