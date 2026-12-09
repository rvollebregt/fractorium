import Foundation
import Testing
@testable import FractoriumCore

extension EngineTests {
    @Suite struct Xforms {
        @Test func readsTransformsIncludingFinal() throws {
            let xforms = try Fixtures.etherealPassage().xforms
            #expect(xforms.count == 4)
            #expect(xforms.last?.isFinal == true)
            #expect(xforms[0].weight == 0.25)
            #expect(abs(xforms[0].colorIndex - 0.337) < 1e-9)
            #expect(xforms[0].xaos == [0, 1, 2.14114])
            #expect(xforms[3].xaos.isEmpty)
        }

        @Test func readsVariationsWithKindAndParameters() throws {
            let first = try Fixtures.etherealPassage().xforms[0]
            let bcircle = try #require(first.variations.first { $0.name == "bcircle" })
            #expect(bcircle.kind == .pre)
            #expect(bcircle.weight == 0.75)
            #expect(bcircle.parameters.map(\.name).contains("scale"))
            #expect(first.variations.contains { $0.name == "julian" && $0.kind == .post })
        }

        @Test func readsAffines() throws {
            let first = try Fixtures.etherealPassage().xforms[0]
            #expect(abs(first.preAffine.a + 2.69086) < 1e-9)
            #expect(first.postAffine != .identity)
        }

        @Test(arguments: XformField.allCases)
        func setsFields(field: XformField) throws {
            var flame = try Fixtures.etherealPassage()
            let result1 = flame.set(field, to: 0.5, xform: 1)
            #expect(result1)
            #expect(flame.xforms[1].value(of: field) == 0.5)
        }

        @Test func clampsColorIndexAndOpacity() throws {
            var flame = try Fixtures.etherealPassage()
            flame.set(.colorIndex, to: 3, xform: 0)
            flame.set(.opacity, to: -1, xform: 0)
            #expect(flame.xforms[0].colorIndex == 1)
            #expect(flame.xforms[0].opacity == 0)
        }

        @Test func rejectsOutOfRangeTransform() throws {
            var flame = try Fixtures.etherealPassage()
            let result2 = flame.set(.weight, to: 1, xform: 9)
            #expect(!result2)
        }

        @Test func setsAffine() throws {
            var flame = try Fixtures.etherealPassage()
            let affine = Affine(a: 0.5, b: 0.1, c: 0.2, d: -0.1, e: 0.5, f: 0.3)
            let result3 = flame.setAffine(affine, kind: .post, xform: 2)
            #expect(result3)
            #expect(flame.xforms[2].postAffine == affine)
        }

        @Test func addsEditsAndRemovesVariation() throws {
            var flame = try Fixtures.etherealPassage()
            let result4 = flame.addVariation("spherical", kind: .normal, weight: 0.4, xform: 2)
            #expect(result4)
            let result5 = flame.addVariation("spherical", kind: .normal, xform: 2)
            #expect(!result5)
            let result6 = flame.setVariationWeight(0.9, name: "spherical", kind: .normal, xform: 2)
            #expect(result6)
            #expect(flame.xforms[2].variations.first { $0.name == "spherical" }?.weight == 0.9)
            let result7 = flame.removeVariation("spherical", kind: .normal, xform: 2)
            #expect(result7)
            #expect(!flame.xforms[2].variations.contains { $0.name == "spherical" })
        }

        @Test func setsVariationParameter() throws {
            var flame = try Fixtures.etherealPassage()
            let result8 = flame.setVariationParameter("power", to: 6, name: "julian", kind: .post, xform: 0)
            #expect(result8)
            let julian = flame.xforms[0].variations.first { $0.name == "julian" }
            #expect(julian?.parameters.first { $0.name == "power" }?.value == 6)
        }

        @Test func setsXaos() throws {
            var flame = try Fixtures.etherealPassage()
            let result9 = flame.setXaos(from: 0, to: 2, value: 0.5)
            #expect(result9)
            #expect(flame.xforms[0].xaos[2] == 0.5)
            let result10 = flame.setXaos(from: 0, to: 3, value: 1)
            #expect(!result10)
        }

        @Test func addsDuplicatesAndDeletesTransforms() throws {
            var flame = try Fixtures.etherealPassage()
            let result11 = flame.addXform()
            #expect(result11 == 3)
            #expect(flame.xformCount == 4)
            #expect(flame.xforms[3].variations.map(\.name) == ["linear"])
            let result12 = flame.duplicateXform(0)
            let copy = try #require(result12)
            #expect(flame.xforms[copy].variations == flame.xforms[0].variations)
            let result13 = flame.deleteXform(copy)
            #expect(result13)
            #expect(flame.xformCount == 4)
        }

        @Test func deletesAndAddsFinalTransform() throws {
            var flame = try Fixtures.etherealPassage()
            let result14 = flame.deleteXform(3)
            #expect(result14)
            #expect(!flame.hasFinalXform)
            let result15 = flame.addFinalXform()
            #expect(result15)
            #expect(flame.hasFinalXform)
            let result16 = flame.addFinalXform()
            #expect(!result16)
        }

        @Test func keepsAtLeastOneTransform() throws {
            try Fixtures.startEngine()
            var darkness = try FlameFileIO.load(from: TestPaths.exampleFile)[6]
            let result17 = darkness.deleteXform(0)
            #expect(!result17)
        }

        @Test func catalogListsRegularVariations() throws {
            try Fixtures.startEngine()
            let catalog = VariationCatalog.all()
            #expect(catalog.count > 100)
            #expect(catalog.contains { $0.name == "linear" })
            #expect(!catalog.contains { $0.name.hasPrefix("pre_") || $0.name.hasPrefix("post_") })
            #expect(catalog.first { $0.name == "julian" }?.parameterCount == 2)
        }
    }
}

struct AffineOperationTests {
    private let sample = Affine(a: 1, b: 2, c: 3, d: 4, e: 5, f: 6)

    @Test func rotateQuarterTurnRotatesAxes() {
        let rotated = AffineOperation.rotate(degrees: 90).applied(to: .identity)
        #expect(abs(rotated.a) < 1e-12)
        #expect(abs(rotated.d - 1) < 1e-12)
        #expect(abs(rotated.b + 1) < 1e-12)
        #expect(abs(rotated.e) < 1e-12)
    }

    @Test func rotateKeepsOffset() {
        let rotated = AffineOperation.rotate(degrees: 33).applied(to: sample)
        #expect(rotated.c == 3)
        #expect(rotated.f == 6)
    }

    @Test func scaleMultipliesLinearPartOnly() {
        #expect(AffineOperation.scale(2).applied(to: sample) == Affine(a: 2, b: 4, c: 3, d: 8, e: 10, f: 6))
    }

    @Test func flipsMirrorOneAxis() {
        #expect(AffineOperation.flipHorizontal.applied(to: sample) == Affine(a: -1, b: -2, c: 3, d: 4, e: 5, f: 6))
        #expect(AffineOperation.flipVertical.applied(to: sample) == Affine(a: 1, b: 2, c: 3, d: -4, e: -5, f: 6))
    }

    @Test func resetReturnsIdentity() {
        #expect(AffineOperation.reset.applied(to: sample) == .identity)
    }
}
