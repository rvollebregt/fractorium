import Foundation

public struct GradientStop: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var position: Double
    public var color: SIMD4<Float>

    public init(id: UUID = UUID(), position: Double, color: SIMD4<Float>) {
        self.id = id
        self.position = min(max(position, 0), 1)
        self.color = color
    }
}

public struct GradientStops: Equatable, Sendable {
    public static let defaultStopCount = 8
    public static let paletteSize = 256

    public private(set) var stops: [GradientStop]

    public init(stops: [GradientStop]) {
        self.stops = stops.sorted { $0.position < $1.position }
    }

    public init(palette: Palette, count: Int = defaultStopCount) {
        let positions = (0..<max(count, 2)).map { Double($0) / Double(max(count, 2) - 1) }
        self.init(stops: positions.map { GradientStop(position: $0, color: palette.color(at: $0)) })
    }

    public func color(at position: Double) -> SIMD4<Float> {
        guard let first = stops.first, let last = stops.last else { return SIMD4(0, 0, 0, 1) }
        if position <= first.position { return first.color }
        if position >= last.position { return last.color }
        let upperIndex = stops.firstIndex { $0.position >= position }!
        let lower = stops[upperIndex - 1], upper = stops[upperIndex]
        let span = upper.position - lower.position
        let t = Float(span > 0 ? (position - lower.position) / span : 0)
        return lower.color + (upper.color - lower.color) * t
    }

    public func palette(named name: String) -> Palette {
        let colors = (0..<Self.paletteSize).map { color(at: Double($0) / Double(Self.paletteSize - 1)) }
        return Palette(name: name, colors: colors)
    }

    public mutating func addStop(at position: Double) -> UUID {
        let stop = GradientStop(position: position, color: color(at: position))
        stops.append(stop)
        sort()
        return stop.id
    }

    @discardableResult
    public mutating func removeStop(_ id: UUID) -> Bool {
        guard stops.count > 2, let index = stops.firstIndex(where: { $0.id == id }) else { return false }
        stops.remove(at: index)
        return true
    }

    public mutating func moveStop(_ id: UUID, to position: Double) {
        guard let index = stops.firstIndex(where: { $0.id == id }) else { return }
        stops[index].position = min(max(position, 0), 1)
        sort()
    }

    public mutating func setColor(_ color: SIMD4<Float>, of id: UUID) {
        guard let index = stops.firstIndex(where: { $0.id == id }) else { return }
        stops[index].color = color
    }

    public mutating func distributeEvenly() {
        let count = stops.count
        for index in stops.indices {
            stops[index].position = count > 1 ? Double(index) / Double(count - 1) : 0
        }
    }

    public mutating func reverse() {
        for index in stops.indices {
            stops[index].position = 1 - stops[index].position
        }
        sort()
    }

    public mutating func randomizeColors<Generator: RandomNumberGenerator>(using generator: inout Generator) {
        for index in stops.indices {
            stops[index].color = SIMD4(.random(in: 0...1, using: &generator), .random(in: 0...1, using: &generator), .random(in: 0...1, using: &generator), 1)
        }
    }

    private mutating func sort() {
        stops.sort { $0.position < $1.position }
    }
}

extension PaletteAdjustment {
    public static func random<Generator: RandomNumberGenerator>(using generator: inout Generator) -> PaletteAdjustment {
        var adjustment = PaletteAdjustment()
        adjustment.hue = Double(Int.random(in: -180...180, using: &generator))
        adjustment.saturation = Double(Int.random(in: -50...50, using: &generator))
        adjustment.brightness = Double(Int.random(in: -50...50, using: &generator))
        adjustment.contrast = Double(Int.random(in: -50...50, using: &generator))
        return adjustment
    }
}
