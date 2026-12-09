import EmberKit
import Foundation

public struct InkColor: Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(hex: String) {
        let value = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    public var hex: String {
        let channels = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return "#" + channels.map { String(format: "%02X", $0) }.joined()
    }

    var components: [Float] { [Float(red), Float(green), Float(blue)] }

    static func list(from flat: [Float]) -> [InkColor] {
        stride(from: 0, to: flat.count - 2, by: 3).map { InkColor(red: Double(flat[$0]), green: Double(flat[$0 + 1]), blue: Double(flat[$0 + 2])) }
    }
}

public struct InkStyle: Equatable, Sendable {
    public enum ColorSource: String, CaseIterable, Sendable {
        case palette
        case glowHue

        var native: ek.InkColorSource {
            switch self {
            case .palette: .palette
            case .glowHue: .glowHue
            }
        }

        init(native: ek.InkColorSource) {
            self = native == .glowHue ? .glowHue : .palette
        }
    }

    public var enabled = false
    public var paper = InkColor(red: 0.98, green: 0.965, blue: 0.935)
    public var autoExposure = true
    public var exposure = 0.0
    public var definition = 0.5
    public var faint = 0.1
    public var cores = 0.3
    public var paperThreshold = 0.06
    public var smoothing = 0.5
    public var grain = 0.0
    public var colorSource = ColorSource.palette

    public init() {}
}

extension InkStyle {
    init(native: ek.InkSettings) {
        enabled = native.enabled
        paper = InkColor.list(from: Array(native.paper)).first ?? paper
        autoExposure = native.autoExposure
        exposure = native.exposure
        definition = native.definition
        faint = native.faint
        cores = native.cores
        paperThreshold = native.paperThreshold
        smoothing = native.smoothing
        grain = native.grain
        colorSource = ColorSource(native: native.colorSource)
    }

    var native: ek.InkSettings {
        var settings = ek.InkSettings()
        settings.enabled = enabled
        settings.paper = ek.ColorList(paper.components)
        settings.autoExposure = autoExposure
        settings.exposure = exposure
        settings.definition = definition
        settings.faint = faint
        settings.cores = cores
        settings.paperThreshold = paperThreshold
        settings.smoothing = smoothing
        settings.grain = grain
        settings.colorSource = colorSource.native
        return settings
    }
}

extension Flame {
    public var ink: InkStyle {
        get { InkStyle(native: native.ink()) }
        set { native.setInk(newValue.native) }
    }
}
