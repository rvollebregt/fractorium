import Foundation
import Testing
@testable import FractoriumCore

enum PreviewWaiting {
    static func finishedFrame(from stream: AsyncStream<PreviewRenderer.Event>, timeout: Duration = .seconds(30)) async throws -> RenderPass {
        try await withThrowingTaskGroup(of: RenderPass.self) { group in
            group.addTask { try await firstFinishedFrame(in: stream) }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw FractoriumError.renderFailed("Timed out waiting for a finished frame.")
            }
            let pass = try await group.next()!
            group.cancelAll()
            return pass
        }
    }

    private static func firstFinishedFrame(in stream: AsyncStream<PreviewRenderer.Event>) async throws -> RenderPass {
        for await event in stream {
            switch event {
            case .frame(let pass) where pass.finished: return pass
            case .failed(let message): throw FractoriumError.renderFailed(message)
            default: continue
            }
        }
        throw FractoriumError.renderFailed("The preview stopped without a finished frame.")
    }

    static func smallFlame(width: Int = 160, height: Int = 90) throws -> Flame {
        var flame = try Fixtures.etherealPassage()
        flame.setSize(width: width, height: height)
        flame[.quality] = 15
        return flame
    }
}

extension EngineTests {
    @Suite struct Library {
        @Test func loadsExampleFileData() throws {
            try Fixtures.startEngine()
            let library = try FlameLibrary(data: Data(contentsOf: TestPaths.exampleFile))
            #expect(library.items.count == 14)
            #expect(Set(library.items.map(\.id)).count == 14)
        }

        @Test func dataRoundTripKeepsFlames() throws {
            try Fixtures.startEngine()
            let library = try FlameLibrary(data: Data(contentsOf: TestPaths.exampleFile))
            let reloaded = try FlameLibrary(data: library.data())
            #expect(reloaded.items.map(\.flame.name) == library.items.map(\.flame.name))
        }

        @Test func untitledLibraryHasOneFlame() throws {
            try Fixtures.startEngine()
            let library = FlameLibrary.untitled()
            #expect(library.items.count == 1)
            #expect(library.items[0].flame.name == "Untitled")
        }

        @Test func invalidDataThrows() throws {
            try Fixtures.startEngine()
            #expect(throws: FractoriumError.self) {
                try FlameLibrary(data: Data("not a flame".utf8))
            }
        }

        @Test func findsItemByID() throws {
            try Fixtures.startEngine()
            let library = try FlameLibrary(data: Data(contentsOf: TestPaths.exampleFile))
            #expect(library.item(withID: library.items[3].id)?.flame.name == library.items[3].flame.name)
            #expect(library.item(withID: UUID()) == nil)
        }
    }

    @Suite struct Fitting {
        @Test func shrinksToMaximumKeepingAspect() throws {
            let fitted = try Fixtures.etherealPassage().fitted(within: 160)
            #expect(fitted.width == 160)
            #expect(fitted.height == 90)
        }

        @Test func keepsSmallerFlamesUnchanged() throws {
            let flame = try Fixtures.etherealPassage()
            let fitted = flame.fitted(within: 4000)
            #expect(fitted.width == flame.width)
            #expect(fitted.height == flame.height)
        }
    }

    @Suite struct Progressive {
        @Test func cpuStepsUntilFinished() throws {
            let renderer = try FlameRenderer(kind: .cpu)
            renderer.setFlame(try PreviewWaiting.smallFlame(), impact: .fullRender)
            var passes: [RenderPass] = []
            repeat {
                passes.append(try renderer.step(subBatches: 2))
            } while !passes.last!.finished && passes.count < 500
            #expect(passes.last!.finished)
            #expect(passes.last!.progress == 1)
            #expect(passes.last!.image.width == 160)
            #expect(passes.last!.image.hasVisibleContent)
        }

        @Test func previewDeliversFinishedFrame() async throws {
            let (stream, continuation) = AsyncStream<PreviewRenderer.Event>.makeStream()
            let preview = try PreviewRenderer(kind: .cpu) { continuation.yield($0) }
            preview.show(try PreviewWaiting.smallFlame())
            let pass = try await PreviewWaiting.finishedFrame(from: stream)
            #expect(pass.image.width == 160)
            #expect(pass.image.height == 90)
        }

        @Test func previewShowsLatestFlame() async throws {
            let (stream, continuation) = AsyncStream<PreviewRenderer.Event>.makeStream()
            let preview = try PreviewRenderer(kind: .cpu) { continuation.yield($0) }
            preview.show(try PreviewWaiting.smallFlame(width: 160, height: 90))
            preview.show(try PreviewWaiting.smallFlame(width: 120, height: 120))
            var pass = try await PreviewWaiting.finishedFrame(from: stream)
            if pass.image.width == 160 {
                pass = try await PreviewWaiting.finishedFrame(from: stream)
            }
            #expect(pass.image.width == 120)
            #expect(pass.image.height == 120)
        }

        @Test func previewFitsLargeFlames() async throws {
            let (stream, continuation) = AsyncStream<PreviewRenderer.Event>.makeStream()
            let preview = try PreviewRenderer(kind: .cpu, maxDimension: 64) { continuation.yield($0) }
            preview.show(try PreviewWaiting.smallFlame())
            let pass = try await PreviewWaiting.finishedFrame(from: stream)
            #expect(pass.image.width == 64)
            #expect(pass.image.height == 36)
        }

        @Test func thumbnailFitsMaximumDimension() async throws {
            try Fixtures.startEngine()
            let thumbnails = try ThumbnailRenderer(kind: .cpu, maxDimension: 96, quality: 10)
            let image = try await thumbnails.thumbnail(for: Fixtures.etherealPassage())
            #expect(image.width == 96)
            #expect(image.height == 54)
        }
    }
}

extension EngineTests {
    @Suite struct Presentation {
        @Test func displayNameReplacesUnderscores() throws {
            #expect(try Fixtures.etherealPassage().displayName == "Ethereal passage by b33rheart")
        }

        @Test func structureSummaryMentionsFinalTransform() throws {
            #expect(try Fixtures.etherealPassage().structureSummary == "3 transforms + final")
        }

        @Test func structureSummaryUsesSingularForOneTransform() throws {
            try Fixtures.startEngine()
            let darkness = try FlameFileIO.load(from: TestPaths.exampleFile)[6]
            #expect(darkness.structureSummary == "1 transform + final")
        }

        @Test func structureSummaryWithoutFinalTransform() throws {
            try Fixtures.startEngine()
            let leaves = try FlameFileIO.load(from: TestPaths.exampleFile)[0]
            #expect(leaves.structureSummary == "3 transforms")
        }
    }
}
