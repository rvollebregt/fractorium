import Foundation

public struct FlameItem: Identifiable, Sendable {
    public let id: UUID
    public var flame: Flame

    public init(id: UUID = UUID(), flame: Flame) {
        self.id = id
        self.flame = flame
    }
}

public struct FlameLibrary: Sendable {
    public var items: [FlameItem]

    public init(items: [FlameItem]) {
        self.items = items
    }

    public init(data: Data) throws {
        guard let xml = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw FractoriumError.loadFailed("The file is not readable text.")
        }
        items = try FlameFileIO.load(xml: xml).map { FlameItem(flame: $0) }
    }

    public static func untitled() -> FlameLibrary {
        var flame = Flame(native: .init())
        flame.name = "Untitled"
        return FlameLibrary(items: [FlameItem(flame: flame)])
    }

    public func data() throws -> Data {
        let xml = FlameFileIO.xml(for: items.map(\.flame))
        guard !xml.isEmpty, let data = xml.data(using: .utf8) else {
            throw FractoriumError.saveFailed("The flames could not be converted to XML.")
        }
        return data
    }

    public func item(withID id: FlameItem.ID?) -> FlameItem? {
        items.first { $0.id == id }
    }
}

extension FlameLibrary {
    @discardableResult
    public mutating func replace(_ flame: Flame, for itemID: FlameItem.ID) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return false }
        items[index].flame = flame
        return true
    }
}

extension FlameLibrary {
    @discardableResult
    public mutating func insert(_ flame: Flame, after itemID: FlameItem.ID?) -> FlameItem.ID {
        let item = FlameItem(flame: flame)
        let index = itemID.flatMap { id in items.firstIndex { $0.id == id } }.map { $0 + 1 } ?? items.count
        items.insert(item, at: index)
        return item.id
    }

    @discardableResult
    public mutating func remove(_ itemID: FlameItem.ID) -> (item: FlameItem, index: Int)? {
        guard items.count > 1, let index = items.firstIndex(where: { $0.id == itemID }) else { return nil }
        return (items.remove(at: index), index)
    }

    public mutating func restore(_ item: FlameItem, at index: Int) {
        items.insert(item, at: min(max(index, 0), items.count))
    }

    @discardableResult
    public mutating func duplicate(_ itemID: FlameItem.ID) -> FlameItem.ID? {
        guard var flame = item(withID: itemID)?.flame else { return nil }
        flame.name += " copy"
        return insert(flame, after: itemID)
    }

    @discardableResult
    public mutating func rename(_ itemID: FlameItem.ID, to name: String) -> Bool {
        guard var flame = item(withID: itemID)?.flame else { return false }
        flame.name = name
        return replace(flame, for: itemID)
    }
}
