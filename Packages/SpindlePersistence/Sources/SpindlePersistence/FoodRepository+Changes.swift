public import Foundation
public import SpindleDomain
import SwiftData

/// What one call changed in the food log, and how to put it back. Small enough to keep with a chat message.
public struct FoodLogChange: Codable, Equatable, Sendable {
    /// Every food that changed, including one that lost a barcode to another.
    public internal(set) var foods: [UUID: GuardedUndo<Food>] = [:]
    public internal(set) var entries: [UUID: GuardedUndo<FoodEntry>] = [:]

    public var isEmpty: Bool {
        foods.isEmpty && entries.isEmpty
    }
}

public extension FoodRepository {
    /// Adds entries, or corrects those with the same ID, and saves new or edited foods with them.
    @discardableResult
    func log(_ entries: [FoodEntry], of foods: [Food] = []) throws -> FoodLogChange {
        try change(entries: entries.map(\.id), affectsFoods: !foods.isEmpty) {
            try foods.forEach(saveMovingBarcodes)
            try entries.forEach(store)
        }
    }

    /// Adds or replaces a food. A barcode belongs to one food, so it leaves any other food that had it.
    /// Past entries keep the numbers they were logged with.
    @discardableResult
    func save(_ food: Food) throws -> FoodLogChange {
        try change(affectsFoods: true) { try saveMovingBarcodes(food) }
    }

    /// Removes the food. Its past entries stay.
    @discardableResult
    func deleteFood(id: UUID) throws -> FoodLogChange {
        try change(affectsFoods: true) { try entity(id).map(modelContext.delete) }
    }

    @discardableResult
    func deleteEntry(id: UUID) throws -> FoodLogChange {
        try change(entries: [id], affectsFoods: false) { try entryEntity(id).map(modelContext.delete) }
    }

    /// Takes a change back. Returns false, and changes nothing, when one of its entries changed again since,
    /// or when a food-only change's food changed again since.
    /// A food stays when it changed since or when something else in the log uses it.
    func undo(_ change: FoodLogChange) throws -> Bool {
        try commit {
            for (id, undo) in change.entries where try !undo.applies(to: entry(id)) {
                return false
            }
            if change.entries.isEmpty {
                for (id, undo) in change.foods where try !undo.applies(to: food(id)) {
                    return false
                }
            }
            for (id, undo) in change.entries {
                if let previous = undo.previous {
                    try store(previous)
                } else {
                    try entryEntity(id).map(modelContext.delete)
                }
            }
            try revertFoods(change.foods)
            return true
        }
    }
}

private extension FoodRepository {
    func change(
        entries ids: [UUID] = [],
        affectsFoods: Bool,
        _ body: () throws -> Void
    ) throws -> FoodLogChange {
        var result = FoodLogChange()
        try commit {
            let foodsBefore = affectsFoods ? try foodsByID() : [:]
            let entriesBefore = try entries(ids)
            try body()
            result.entries = try Self.differences(from: entriesBefore, to: entries(ids))
            if affectsFoods {
                result.foods = try Self.differences(from: foodsBefore, to: foodsByID())
            }
        }
        return result
    }

    static func differences<Value>(
        from before: [UUID: Value], to after: [UUID: Value]
    ) -> [UUID: GuardedUndo<Value>] {
        Set(before.keys).union(after.keys).reduce(into: [:]) { found, id in
            if before[id] != after[id] {
                found[id] = GuardedUndo(expected: after[id], previous: before[id])
            }
        }
    }

    func revertFoods(_ changes: [UUID: GuardedUndo<Food>]) throws {
        let everything = DateInterval(start: .distantPast, end: .distantFuture)
        let used = try changes.isEmpty ? [] : Set(entries(in: everything).map(\.foodID))
        for (id, undo) in changes where undo.previous == nil && !used.contains(id) {
            if try undo.applies(to: food(id)) {
                try entity(id).map(modelContext.delete)
            }
        }
        let reverted = try changes.filter { try $1.previous != nil && $1.applies(to: food($0)) }
        // Foods in the change get their own barcodes back. Any other food keeps what it has.
        let taken = try foods().filter { reverted[$0.id] == nil }
            .reduce(into: Set()) { $0.formUnion($1.barcodes) }
        for previous in reverted.values.compactMap(\.previous) {
            try store(previous.removing(barcodes: taken))
        }
    }
}

extension FoodRepository {
    func saveMovingBarcodes(_ food: Food) throws {
        for other in try foods()
            where other.id != food.id && !other.barcodes.isDisjoint(with: food.barcodes)
        {
            try store(other.removing(barcodes: food.barcodes))
        }
        try store(food)
    }
}

private extension FoodRepository {
    func foodsByID() throws -> [UUID: Food] {
        try Dictionary(foods().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func entries(_ ids: [UUID]) throws -> [UUID: FoodEntry] {
        try ids.reduce(into: [:]) { $0[$1] = try entry($1) }
    }

    func entry(_ id: UUID) throws -> FoodEntry? {
        try entryEntity(id).map { try decoder.decode(FoodEntry.self, from: $0.payload) }
    }

    func food(_ id: UUID) throws -> Food? {
        try entity(id).map { try decoder.decode(Food.self, from: $0.payload) }
    }
}
