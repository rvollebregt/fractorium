import CxxStdlib
import EmberKit
import Foundation

public struct Palette: Equatable, Sendable {
    public var name: String
    public var colors: [SIMD4<Float>]

    public init(name: String, colors: [SIMD4<Float>]) {
        self.name = name
        self.colors = colors
    }

    init(name: String, native: ek.ColorList) {
        let values = native.map { $0 }
        let colors = stride(from: 0, to: values.count - 3, by: 4).map { SIMD4(values[$0], values[$0 + 1], values[$0 + 2], values[$0 + 3]) }
        self.init(name: name, colors: colors)
    }

    var native: ek.ColorList {
        var list = ek.ColorList()
        colors.forEach { list.push_back($0.x); list.push_back($0.y); list.push_back($0.z); list.push_back($0.w) }
        return list
    }

    public func color(at position: Double) -> SIMD4<Float> {
        guard !colors.isEmpty else { return SIMD4(0, 0, 0, 1) }
        let clamped = min(max(position, 0), 1)
        return colors[Int((clamped * Double(colors.count - 1)).rounded())]
    }

    public func samples(_ count: Int) -> [SIMD4<Float>] {
        guard count > 1 else { return [color(at: 0)] }
        return (0..<count).map { color(at: Double($0) / Double(count - 1)) }
    }
}

public struct PaletteAdjustment: Equatable, Sendable {
    public var hue: Double = 0
    public var saturation: Double = 0
    public var brightness: Double = 0
    public var contrast: Double = 0
    public var blur: Double = 0
    public var frequency: Double = 1

    public init() {}

    public static let none = PaletteAdjustment()

    public var isNone: Bool { self == .none }

    public func applied(to base: Palette) -> Palette {
        guard !isNone else { return base }
        var values = ek.PaletteAdjustmentValues()
        values.hue = hue
        values.saturation = saturation
        values.brightness = brightness
        values.contrast = contrast
        values.blur = Int32(blur.rounded())
        values.frequency = Int32(frequency.rounded())
        return Palette(name: base.name, native: ek.adjustPalette(base.native, values))
    }
}

public enum PaletteAdjustmentField: CaseIterable, Sendable {
    case hue, saturation, brightness, contrast, blur, frequency

    public var slider: SliderConfig {
        switch self {
        case .hue: SliderConfig(label: "Hue", range: -180...180, step: 1, fractionDigits: 0, defaultValue: 0)
        case .saturation: SliderConfig(label: "Saturation", range: -100...100, step: 1, fractionDigits: 0, defaultValue: 0)
        case .brightness: SliderConfig(label: "Brightness", range: -255...255, step: 1, fractionDigits: 0, defaultValue: 0)
        case .contrast: SliderConfig(label: "Contrast", range: -100...100, step: 1, fractionDigits: 0, defaultValue: 0)
        case .blur: SliderConfig(label: "Blur", range: 0...127, step: 1, fractionDigits: 0, defaultValue: 0)
        case .frequency: SliderConfig(label: "Frequency", range: 1...10, step: 1, fractionDigits: 0, defaultValue: 1)
        }
    }

    public var keyPath: WritableKeyPath<PaletteAdjustment, Double> {
        switch self {
        case .hue: \.hue
        case .saturation: \.saturation
        case .brightness: \.brightness
        case .contrast: \.contrast
        case .blur: \.blur
        case .frequency: \.frequency
        }
    }
}

public struct PaletteCollection: Identifiable, Hashable, Sendable {
    public let path: String

    public var id: String { path }
    public var name: String { URL(fileURLWithPath: path).lastPathComponent }
}

public enum PaletteLibrary {
    public static func load(file url: URL) throws {
        let status = ek.loadPaletteFile(std.string(url.path))
        guard status.ok else {
            throw FractoriumError.loadFailed(String(status.message))
        }
    }

    public static func collections() -> [PaletteCollection] {
        ek.paletteCollections().map { PaletteCollection(path: String($0)) }
    }

    public static func palettes(in collection: PaletteCollection) -> [Palette] {
        ek.palettesInCollection(std.string(collection.path)).map { Palette(name: String($0.name), native: $0.colors) }
    }
}

extension Flame {
    public var palette: Palette {
        get { Palette(name: String(native.paletteName()), native: native.paletteColors()) }
        set { native.setPaletteColors(newValue.native, std.string(newValue.name)) }
    }
}

public struct PaletteState: Equatable, Sendable {
    public var base: Palette
    public var adjustment: PaletteAdjustment

    public init(base: Palette, adjustment: PaletteAdjustment = .none) {
        self.base = base
        self.adjustment = adjustment
    }

    public var applied: Palette { adjustment.applied(to: base) }

    public func choosing(_ palette: Palette) -> PaletteState {
        PaletteState(base: palette)
    }

    public func setting(_ field: PaletteAdjustmentField, to value: Double) -> PaletteState {
        var copy = self
        copy.adjustment[keyPath: field.keyPath] = value
        return copy
    }
}
