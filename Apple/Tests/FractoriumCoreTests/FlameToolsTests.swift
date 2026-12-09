import Foundation
import Testing
@testable import FractoriumCore

extension EngineTests {
    @Suite struct Tools {
        @Test func randomFlameHasTransformsAndSize() throws {
            try Fixtures.startEngine()
            let flame = FlameTools.random(width: 320, height: 200)
            #expect(flame.xformCount > 0)
            #expect(flame.width == 320 && flame.height == 200)
            #expect(flame.palette.colors.count == 256)
        }

        @Test func randomFlameRenders() throws {
            try Fixtures.startEngine()
            var flame = FlameTools.random(width: 96, height: 64)
            flame[.quality] = 10
            let image = try FlameRenderer(kind: .cpu).render(flame)
            #expect(image.width == 96 && image.height == 64)
        }

        @Test(arguments: MutationMode.allCases)
        func mutationKeepsAValidFlame(mode: MutationMode) throws {
            let mutated = FlameTools.mutated(try Fixtures.etherealPassage(), mode: mode)
            #expect(mutated.xformCount > 0)
            #expect(try FlameFileIO.load(xml: mutated.xml).count == 1)
        }

        @Test(arguments: CrossMode.allCases)
        func crossCombinesTwoFlames(mode: CrossMode) throws {
            try Fixtures.startEngine()
            let flames = try FlameFileIO.load(from: TestPaths.exampleFile)
            let child = FlameTools.crossed(flames[0], flames[4], mode: mode)
            #expect(child.xformCount > 0)
        }

        @Test(arguments: SymmetryKind.allCases)
        func symmetryAddsTransforms(kind: SymmetryKind) throws {
            var flame = try Fixtures.etherealPassage()
            let before = flame.xformCount
            flame.addSymmetry(kind)
            #expect(flame.xformCount > before)
        }

        @Test func flattenAddsAndUnflattenRemovesFlattenVariation() throws {
            var flame = try Fixtures.etherealPassage()
            let flattened = flame.flatten()
            #expect(flattened)
            #expect(flame.xforms.contains { $0.variations.contains { $0.name == "flatten" } })
            let unflattened = flame.unflatten()
            #expect(unflattened)
            #expect(!flame.xforms.contains { $0.variations.contains { $0.name == "flatten" } })
        }

        @Test func rotationSequenceRotatesTransforms() throws {
            let frames = FlameTools.rotationSequence(try Fixtures.etherealPassage(), frames: 4)
            #expect(frames.count == 4)
            #expect(frames[0].xforms[0].preAffine != frames[1].xforms[0].preAffine)
            #expect(frames[3].name.hasSuffix(" 4"))
        }
    }

    @Suite struct LibraryEditing {
        private func library() throws -> FlameLibrary {
            try Fixtures.startEngine()
            return try FlameLibrary(data: Data(contentsOf: TestPaths.exampleFile))
        }

        @Test func insertsAfterTheGivenFlame() throws {
            var library = try library()
            let id = library.insert(try Fixtures.etherealPassage(), after: library.items[1].id)
            #expect(library.items[2].id == id)
            #expect(library.items.count == 15)
        }

        @Test func removeAndRestoreKeepPosition() throws {
            var library = try library()
            let removal = library.remove(library.items[3].id)
            let removed = try #require(removal)
            #expect(library.items.count == 13)
            library.restore(removed.item, at: removed.index)
            #expect(library.items[3].id == removed.item.id)
        }

        @Test func neverRemovesTheLastFlame() throws {
            var library = FlameLibrary.untitled()
            let removed = library.remove(library.items[0].id)
            #expect(removed == nil)
        }

        @Test func duplicateAndRename() throws {
            var library = try library()
            let duplicated = library.duplicate(library.items[0].id)
            let copy = try #require(duplicated)
            #expect(library.item(withID: copy)?.flame.name.hasSuffix(" copy") == true)
            let renamed = library.rename(copy, to: "Mine")
            #expect(renamed)
            #expect(library.item(withID: copy)?.flame.name == "Mine")
        }
    }
}

extension EngineTests {
    @Suite struct TransformCopying {
        @Test func copiesRegularTransformIntoAnotherFlame() throws {
            try Fixtures.startEngine()
            let flames = try FlameFileIO.load(from: TestPaths.exampleFile)
            var target = flames[0]
            let copied = target.appendXform(from: flames[4], index: 1)
            #expect(copied == 3)
            #expect(target.xforms[3].variations == flames[4].xforms[1].variations)
        }

        @Test func copiesFinalTransformAsFinal() throws {
            try Fixtures.startEngine()
            let flames = try FlameFileIO.load(from: TestPaths.exampleFile)
            var target = flames[0]
            _ = target.appendXform(from: flames[4], index: 3)
            #expect(target.hasFinalXform)
        }

        @Test func rejectsMissingTransform() throws {
            var flame = try Fixtures.etherealPassage()
            let copied = flame.appendXform(from: flame, index: 99)
            #expect(copied == nil)
        }
    }
}
