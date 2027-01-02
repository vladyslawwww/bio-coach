import Foundation
public import SpindleDomain
import SwiftData

public extension FoodRepository {
    /// For tests and launch scenarios. Nothing reaches the disk.
    static func inMemory(foods: [Food] = [], entries: [FoodEntry] = []) throws -> FoodRepository {
        let container = try SpindleDatabase.makeDefaultContainer(inMemoryOnly: true)
        let context = ModelContext(container)
        let encoder = JSONEncoder()
        for food in foods {
            try context.insert(FoodEntity(id: food.id, payload: encoder.encode(food)))
        }
        for entry in entries {
            try context.insert(FoodEntryEntity(
                id: entry.id, loggedAt: entry.loggedAt, payload: encoder.encode(entry)
            ))
        }
        try context.save()
        return FoodRepository(modelContainer: container)
    }
}
