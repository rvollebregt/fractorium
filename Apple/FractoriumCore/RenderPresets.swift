import Foundation

public struct SavedRenderSettings: Codable, Equatable, Sendable {
    public var width: Int
    public var height: Int
    public var quality: Double
    public var supersample: Int
    public var format: String
    public var transparent: Bool
    public var earlyClip: Bool
    public var saveFlameXML: Bool
    public var device: String
    public var keepAspect: Bool

    public init(_ settings: FinalRenderSettings, keepAspect: Bool) {
        width = settings.width
        height = settings.height
        quality = settings.quality
        supersample = settings.supersample
        format = settings.format.rawValue
        transparent = settings.transparent
        earlyClip = settings.earlyClip
        saveFlameXML = settings.saveFlameXML
        device = settings.device == .gpu ? "gpu" : "cpu"
        self.keepAspect = keepAspect
    }

    public func applied(to base: FinalRenderSettings, gpuAvailable: Bool) -> FinalRenderSettings {
        var settings = base
        settings.width = max(width, 1)
        settings.height = max(height, 1)
        settings.quality = max(quality, 1)
        settings.supersample = min(max(supersample, 1), 4)
        settings.format = ImageFormat(rawValue: format) ?? base.format
        settings.transparent = transparent && settings.format.supportsTransparency
        settings.earlyClip = earlyClip
        settings.saveFlameXML = saveFlameXML
        settings.device = device == "gpu" && gpuAvailable ? .gpu : .cpu
        return settings
    }

    public var summary: String {
        "\(width) × \(height) · quality \(Int(quality)) · supersample \(supersample) · \(format) · \(device.uppercased())"
    }
}

public struct RenderPreset: Codable, Equatable, Identifiable, Sendable {
    public var name: String
    public var settings: SavedRenderSettings

    public var id: String { name }

    public init(name: String, settings: SavedRenderSettings) {
        self.name = name
        self.settings = settings
    }
}

public protocol PresetStorage: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
}

extension UserDefaults: PresetStorage {}

public final class InMemoryPresetStorage: PresetStorage, @unchecked Sendable {
    private var values: [String: Data] = [:]

    public init() {}

    public func data(forKey key: String) -> Data? {
        values[key]
    }

    public func set(_ value: Any?, forKey key: String) {
        values[key] = value as? Data
    }

    public func removeObject(forKey key: String) {
        values[key] = nil
    }
}

public final class RenderPresetStore: @unchecked Sendable {
    public static let presetsKey = "FractoriumRenderPresets"
    public static let lastUsedKey = "FractoriumLastRenderSettings"

    private let defaults: PresetStorage

    public init(defaults: PresetStorage = UserDefaults.standard) {
        self.defaults = defaults
    }

    public var presets: [RenderPreset] {
        decode([RenderPreset].self, key: Self.presetsKey) ?? []
    }

    public var lastUsed: SavedRenderSettings? {
        get { decode(SavedRenderSettings.self, key: Self.lastUsedKey) }
        set { encode(newValue, key: Self.lastUsedKey) }
    }

    @discardableResult
    public func save(_ name: String, settings: SavedRenderSettings) -> RenderPreset? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let preset = RenderPreset(name: trimmed, settings: settings)
        var all = presets.filter { $0.name != trimmed }
        all.append(preset)
        encode(all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, key: Self.presetsKey)
        return preset
    }

    public func delete(_ name: String) {
        encode(presets.filter { $0.name != name }, key: Self.presetsKey)
    }

    private func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func encode<T: Encodable>(_ value: T?, key: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}
