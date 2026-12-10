import Foundation
import FractoriumCore

enum EngineSetup {
    private static let startResult: Result<Void, any Error> = Result {
        guard let palettes = Bundle.main.url(forResource: "flam3-palettes", withExtension: "xml") else {
            throw FractoriumError.engineStartFailed("The palette file is missing from the app bundle.")
        }
        try FractoriumEngine.start(paletteFile: palettes)
        FractoriumEngine.gpuBackend = AppSettings.gpuBackend
        for url in bundledPaletteFiles() {
            try? PaletteLibrary.load(file: url)
        }
    }

    private static func bundledPaletteFiles() -> [URL] {
        ["gradient", "ugr"].flatMap { Bundle.main.urls(forResourcesWithExtension: $0, subdirectory: nil) ?? [] }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func start() throws {
        try startResult.get()
    }

    static var preferredRenderer: FlameRenderer.Kind {
        AppSettings.preferredRenderer
    }
}
