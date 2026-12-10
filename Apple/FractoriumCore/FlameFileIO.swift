import CxxStdlib
import EmberKit
import Foundation

public enum FlameFileIO {
    public static func load(from url: URL) throws -> [Flame] {
        try flames(from: ek.FlameFile.load(std.string(url.path)))
    }

    public static func load(xml: String) throws -> [Flame] {
        try flames(from: ek.FlameFile.loadXml(std.string(xml)))
    }

    public static func xml(for flames: [Flame]) -> String {
        String(ek.FlameFile.toXml(nativeList(flames)))
    }

    public static func save(_ flames: [Flame], to url: URL) throws {
        let status = ek.FlameFile.save(std.string(url.path), nativeList(flames))
        guard status.ok else {
            throw FractoriumError.saveFailed(String(status.message))
        }
    }

    private static func nativeList(_ flames: [Flame]) -> ek.FlameList {
        var natives = ek.FlameList()
        flames.forEach { natives.push_back($0.native) }
        return natives
    }

    private static func flames(from result: ek.LoadResult) throws -> [Flame] {
        guard result.ok else {
            throw FractoriumError.loadFailed(String(result.message))
        }
        return result.flames.map { Flame(native: $0) }
    }
}
