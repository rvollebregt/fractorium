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

    public static var gpuBackend: GpuBackend {
        get { GpuBackend(native: ek.gpuBackend()) }
        set { ek.setGpuBackend(newValue.native) }
    }

    public static func isAvailable(_ backend: GpuBackend) -> Bool {
        ek.gpuBackendAvailable(backend.native)
    }
}
