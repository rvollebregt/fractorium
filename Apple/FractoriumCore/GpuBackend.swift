import EmberKit
import Foundation

public enum GpuBackend: String, Sendable, CaseIterable, Codable {
    case openCL
    case metal

    public var displayName: String {
        switch self {
        case .openCL: "OpenCL"
        case .metal: "Metal"
        }
    }

    var native: ek.GpuBackend {
        switch self {
        case .openCL: .openCL
        case .metal: .metal
        }
    }

    init(native: ek.GpuBackend) {
        self = native == .metal ? .metal : .openCL
    }
}

public enum GpuBackendPreference {
    public static let key = "gpuBackend"
    public static let appDefaultsDomain = "org.fractorium.Fractorium"
    public static let environmentKey = "FRACTORIUM_GPU_BACKEND"
    public static let preferred = GpuBackend.metal

    public static func backend(named name: String?, isAvailable: (GpuBackend) -> Bool = FractoriumEngine.isAvailable) -> GpuBackend {
        let requested = name.flatMap { GpuBackend(rawValue: $0) } ?? preferred
        if isAvailable(requested) { return requested }
        return GpuBackend.allCases.first(where: isAvailable) ?? requested
    }

    public static func stored(in defaults: UserDefaults?) -> GpuBackend {
        backend(named: defaults?.string(forKey: key))
    }

    public static func forServer(environment: [String: String], appDefaults: UserDefaults?) -> GpuBackend {
        backend(named: environment[environmentKey] ?? appDefaults?.string(forKey: key))
    }
}
