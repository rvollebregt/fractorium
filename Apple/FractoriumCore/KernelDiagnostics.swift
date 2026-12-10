import CxxStdlib
import EmberKit

public struct MetalTranslation: Sendable {
    public let ok: Bool
    public let source: String
    public let error: String
    public let entryPoints: [String]
}

public struct KernelBuildReport: Sendable {
    public let built: Int
    public let failures: [String]
}

public enum KernelDiagnostics {
    public static func translateToMetal(_ openCLSource: String) -> MetalTranslation {
        let result = ek.translateKernelToMetal(std.string(openCLSource))
        return MetalTranslation(ok: result.ok, source: String(result.source), error: String(result.error), entryPoints: result.entryPoints.map { String($0) })
    }

    public static func buildRendererKernels(backend: GpuBackend, variationStride: Int) -> KernelBuildReport {
        let report = ek.buildRendererKernels(backend.native, Int32(variationStride))
        return KernelBuildReport(built: Int(report.built), failures: report.failures.map { String($0) })
    }
}
