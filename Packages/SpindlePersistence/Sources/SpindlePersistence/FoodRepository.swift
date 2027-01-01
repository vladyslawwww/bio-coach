public import Foundation
public import SpindleDomain
public import SwiftData

@Model
final class FoodEntity {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

@Model
final class FoodEntryEntity {
    #Index<FoodEntryEntity>([\.loggedAt])

    @Attribute(.unique) var id: UUID
    var loggedAt: Date
    var payload: Data

    init(id: UUID, loggedAt: Date, payload: Data) {
        self.id = id
        self.loggedAt = loggedAt
        self.payload = payload
    }
}

/// What an import changed, so it can be taken back.
public struct FoodImportReceipt: Equatable, Sendable {
    public let added: [FoodEntry]
    let replaced: [FoodEntry]
    let addedFoods: [UUID]
    /// Days left alone because food was already logged in Spindle.
    public let skippedDays: Int
}

/// Keeps the user's foods and what they ate on this device. Every call saves completely or not at all.
@ModelActor
public actor FoodRepository {
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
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

    /// Adds or replaces a food. A barcode belongs to one food, so it leaves any other food that had it.
    public func save(_ food: Food) throws {
        try commit {
            for other in try foods()
                where other.id != food.id && !other.barcodes.isDisjoint(with: food.barcodes)
            {
                try store(other.removing(barcodes: food.barcodes))
            }
            try store(food)
        }
    }

    /// Removes the food. Its past entries stay.
    public func deleteFood(id: UUID) throws {
        try commit {
            try entity(id).map(modelContext.delete)
        }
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

    /// Adds an entry or corrects the one with the same ID, including its time.
    public func save(_ entry: FoodEntry) throws {
        try commit { try store(entry) }
    }

    public func deleteEntry(id: UUID) throws {
        try commit {
            try entryEntity(id).map(modelContext.delete)
        }
    }

    /// Adds past days from another app. A day imported before is replaced, and a day with food logged in
    /// Spindle is left alone.
    public func importHistory(
        _ entries: [FoodEntry],
        foods: [Food],
        calendar: Calendar
    ) throws -> FoodImportReceipt {
        var added: [FoodEntry] = []
        var replaced: [FoodEntry] = []
        var skippedDays = 0
        try commit {
            for (day, incoming) in Dictionary(
                grouping: entries,
                by: { calendar.startOfDay(for: $0.loggedAt) }
            ) {
                let interval = calendar.dateInterval(of: .day, for: day) ?? DateInterval(
                    start: day,
                    duration: 0
                )
                let present = try self.entries(in: interval)
                guard present.allSatisfy({ $0.source != .manualEntry }) else {
                    skippedDays += 1
                    continue
                }
                try present.forEach { try entryEntity($0.id).map(modelContext.delete) }
                try incoming.forEach(store)
                replaced += present
                added += incoming
            }
            let used = Set(added.map(\.foodID))
            try foods.filter { used.contains($0.id) }.forEach(store)
        }
        return FoodImportReceipt(
            added: added,
            replaced: replaced,
            addedFoods: foods.map(\.id),
            skippedDays: skippedDays
        )
    }

    /// Takes an import back. A food it added stays if something logged since uses it.
    public func undo(_ receipt: FoodImportReceipt) throws {
        try commit {
            try receipt.added.forEach { try entryEntity($0.id).map(modelContext.delete) }
            try receipt.replaced.forEach(store)
            let everything = DateInterval(start: .distantPast, end: .distantFuture)
            let used = try Set(entries(in: everything).map(\.foodID))
            for id in receipt.addedFoods where !used.contains(id) {
                try entity(id).map(modelContext.delete)
            }
        }
    }

    private func store(_ entry: FoodEntry) throws {
        let payload = try encoder.encode(entry)
        if let stored = try entryEntity(entry.id) {
            stored.loggedAt = entry.loggedAt
            stored.payload = payload
        } else {
            modelContext.insert(FoodEntryEntity(id: entry.id, loggedAt: entry.loggedAt, payload: payload))
        }
    }

    private func store(_ food: Food) throws {
        let payload = try encoder.encode(food)
        if let stored = try entity(food.id) {
            stored.payload = payload
        } else {
            modelContext.insert(FoodEntity(id: food.id, payload: payload))
        }
    }

    private func entity(_ id: UUID) throws -> FoodEntity? {
        try modelContext.fetch(FetchDescriptor<FoodEntity>(predicate: #Predicate { $0.id == id })).first
    }

    private func entryEntity(_ id: UUID) throws -> FoodEntryEntity? {
        try modelContext.fetch(FetchDescriptor<FoodEntryEntity>(predicate: #Predicate { $0.id == id })).first
    }

    private func commit(_ change: () throws -> Void) throws {
        do {
            try change()
            try saveOperation(modelContext)
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}

private extension Food {
    func removing(barcodes taken: Set<String>) throws -> Self {
        try Self(
            id: id,
            name: name,
            brand: brand,
            barcodes: barcodes.subtracting(taken),
            unit: unit,
            facts: facts,
            portions: portions,
            origin: origin,
            estimateMargin: estimateMargin
        )
    }
}
