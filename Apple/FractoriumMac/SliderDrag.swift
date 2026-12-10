struct SliderDrag: Equatable {
    private(set) var start: Double?
    private(set) var latest: Double?

    var isActive: Bool { start != nil }

    mutating func begin(at value: Double) {
        start = value
        latest = value
    }

    mutating func update(to value: Double) {
        latest = value
    }

    mutating func end() -> (from: Double, to: Double)? {
        defer {
            start = nil
            latest = nil
        }
        guard let start, let latest else { return nil }
        return (start, latest)
    }
}
