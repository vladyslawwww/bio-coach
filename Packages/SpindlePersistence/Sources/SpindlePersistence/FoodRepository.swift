public import Foundation
public import SpindleDomain
public import SwiftData

/// Keeps the user's foods and what they ate on this device. Every call saves completely or not at all.
@ModelActor
public actor FoodRepository {
    private let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    private var saveOperation: @Sendable (ModelContext) throws -> Void = { try $0.save() }

    func setSaveOperation(_ operation: @escaping @Sendable (ModelContext) throws -> Void) {
        saveOperation = operation
    }

    public func foods() throws -> [Food] {
        try modelContext.fetch(FetchDescriptor<FoodEntity>())
            .map { try decoder.decode(Food.self, from: $0.payload) }
            .sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
    }

    public func food(barcode: String) throws -> Food? {
        try foods().first { $0.barcodes.contains(barcode) }
    }

    /// Entries from the start of the interval up to, but not including, its end, oldest first.
    public func entries(in interval: DateInterval) throws -> [FoodEntry] {
        let (start, end) = (interval.start, interval.end)
        let stored = try modelContext.fetch(FetchDescriptor<FoodEntryEntity>(
            predicate: #Predicate { $0.loggedAt >= start && $0.loggedAt < end }
        ))
        return try stored
            .map { try decoder.decode(FoodEntry.self, from: $0.payload) }
            .sorted { ($0.loggedAt, $0.id.uuidString) < ($1.loggedAt, $1.id.uuidString) }
    }

    func store(_ entry: FoodEntry) throws {
        let payload = try encoder.encode(entry)
        if let stored = try entryEntity(entry.id) {
            stored.loggedAt = entry.loggedAt
            stored.payload = payload
        } else {
            modelContext.insert(FoodEntryEntity(id: entry.id, loggedAt: entry.loggedAt, payload: payload))
        }
    }

    func store(_ food: Food) throws {
        let payload = try encoder.encode(food)
        if let stored = try entity(food.id) {
            stored.payload = payload
        } else {
            modelContext.insert(FoodEntity(id: food.id, payload: payload))
        }
    }

    func entity(_ id: UUID) throws -> FoodEntity? {
        try modelContext.fetch(FetchDescriptor<FoodEntity>(predicate: #Predicate { $0.id == id })).first
    }

    func entryEntity(_ id: UUID) throws -> FoodEntryEntity? {
        try modelContext.fetch(FetchDescriptor<FoodEntryEntity>(predicate: #Predicate { $0.id == id })).first
    }

    /// Separate repository actors can share the app database. Keep the barcode ownership
    /// check and the save in one critical section, including undo and import.
    private static let writeLock = NSLock()

    func commit<Result>(_ change: () throws -> Result) throws -> Result {
        Self.writeLock.lock()
        defer { Self.writeLock.unlock() }
        do {
            let result = try change()
            try saveOperation(modelContext)
            return result
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}
