import CxxStdlib
import EmberKit
import Foundation

public enum FractoriumEngine {
    public static func start(paletteFile: URL) throws {
        let status = ek.initializeEngine(std.string(paletteFile.path))
        guard status.ok else {
            throw FractoriumError.engineStartFailed(String(status.message))
        }
    }

    public static var gpuAvailable: Bool {
        ek.gpuAvailable()
    }
}
