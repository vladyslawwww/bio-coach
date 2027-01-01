public import Foundation
public import SpindleDomain

/// Keeps the user's foods and what they ate on this device.
public actor FoodRepository {
    private struct Archive: Codable {
        var foods: [UUID: Food] = [:]
        var entries: [UUID: FoodEntry] = [:]
    }

    private let file: URL?
    private var memory = Archive()

    public init(file: URL?) {
        self.file = file
    }

    public func foods() throws -> [Food] {
        try read().foods.values.sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
    }

    public func food(barcode: String) throws -> Food? {
        try read().foods.values.first { $0.barcodes.contains(barcode) }
    }

    /// Adds or replaces a food. A barcode belongs to one food, so it leaves any other food that had it.
    public func save(_ food: Food) throws {
        var archive = try read()
        for other in archive.foods.values where other.id != food.id {
            guard !other.barcodes.isDisjoint(with: food.barcodes) else { continue }
            archive.foods[other.id] = try Food(
                id: other.id,
                name: other.name,
                brand: other.brand,
                barcodes: other.barcodes.subtracting(food.barcodes),
                unit: other.unit,
                factsPer100: other.factsPer100,
                portions: other.portions,
                origin: other.origin
            )
        }
        archive.foods[food.id] = food
        try write(archive)
    }

    /// Removes the food. Its past entries stay.
    public func deleteFood(id: UUID) throws {
        var archive = try read()
        guard archive.foods.removeValue(forKey: id) != nil else { return }
        try write(archive)
    }

    /// Entries from the start of the interval up to, but not including, its end, oldest first.
    public func entries(in interval: DateInterval) throws -> [FoodEntry] {
        try read().entries.values
            .filter { $0.loggedAt >= interval.start && $0.loggedAt < interval.end }
            .sorted { ($0.loggedAt, $0.id.uuidString) < ($1.loggedAt, $1.id.uuidString) }
    }

    /// Adds or replaces an entry.
    public func save(_ entry: FoodEntry) throws {
        var archive = try read()
        archive.entries[entry.id] = entry
        try write(archive)
    }

    public func deleteEntry(id: UUID) throws {
        var archive = try read()
        guard archive.entries.removeValue(forKey: id) != nil else { return }
        try write(archive)
    }

    private func read() throws -> Archive {
        guard let file else { return memory }
        return try JSONFileStorage.read(Archive.self, from: file, default: Archive())
    }

    private func write(_ archive: Archive) throws {
        guard let file else {
            memory = archive
            return
        }
        try JSONFileStorage.write(archive, to: file)
    }
}
