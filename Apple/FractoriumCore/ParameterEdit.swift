import Foundation

extension FlameParameter {
    public func renderImpact(from oldValue: Double, to newValue: Double) -> RenderImpact {
        switch self {
        case .gamma, .gammaThreshold, .vibrancy, .highlightPower, .spatialFilterRadius:
            .accumOnly
        case .brightness, .deMinRadius, .deMaxRadius, .deCurve:
            .filterAndAccum
        case .quality:
            newValue > oldValue ? .keepIterating : .fullRender
        case .centerX, .centerY, .scale, .zoom, .rotate, .supersample:
            .fullRender
        }
    }
}

public struct ParameterEdit: Equatable, Sendable {
    public let itemID: FlameItem.ID
    public let parameter: FlameParameter
    public let oldValue: Double
    public let newValue: Double

    public init(itemID: FlameItem.ID, parameter: FlameParameter, oldValue: Double, newValue: Double) {
        self.itemID = itemID
        self.parameter = parameter
        self.oldValue = oldValue
        self.newValue = newValue
    }

    public var inverse: ParameterEdit {
        ParameterEdit(itemID: itemID, parameter: parameter, oldValue: newValue, newValue: oldValue)
    }

    public var impact: RenderImpact {
        parameter.renderImpact(from: oldValue, to: newValue)
    }

    public var isNoChange: Bool {
        oldValue == newValue
    }
}

extension FlameLibrary {
    public func value(of parameter: FlameParameter, for itemID: FlameItem.ID) -> Double? {
        item(withID: itemID)?.flame[parameter]
    }

    @discardableResult
    public mutating func apply(_ edit: ParameterEdit) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == edit.itemID }) else { return false }
        items[index].flame[edit.parameter] = edit.newValue
        return true
    }
}
