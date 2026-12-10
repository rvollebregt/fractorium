import Foundation
@testable import FractoriumCore

enum TestPaths {
    static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static let paletteFile = repositoryRoot.appending(path: "Data/flam3-palettes.xml")
    static let exampleFile = repositoryRoot.appending(path: "Apple/Tests/Fixtures/b33rheart_examples.flame")

    static func temporaryFile(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appending(path: "FractoriumCoreTests-\(UUID().uuidString)-\(name)")
    }
}

enum Fixtures {
    static func startEngine() throws {
        try FractoriumEngine.start(paletteFile: TestPaths.paletteFile)
    }

    static func etherealPassage() throws -> Flame {
        try startEngine()
        return try FlameFileIO.load(from: TestPaths.exampleFile)[4]
    }
}

extension RenderedImage {
    var hasVisibleContent: Bool {
        rgba.enumerated().contains { index, byte in index % 4 != 3 && byte > 16 }
    }
}
