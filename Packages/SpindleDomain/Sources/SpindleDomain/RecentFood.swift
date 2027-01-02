public import Foundation

/// A food eaten before, with the amount it was last logged in.
public struct RecentFood: Identifiable, Equatable, Sendable {
    public let food: Food
    /// Nil when the food is measured in another unit now: 150 g is not 150 servings.
    public let lastAmount: Double?

    public var id: UUID {
        food.id
    }

    /// Foods from the log, most recently eaten first. Foods that were deleted since are left out.
    public static func list(from entries: [FoodEntry], foods: [Food]) -> [Self] {
        let saved = Dictionary(foods.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen: Set<UUID> = []
        return entries.sorted { $0.loggedAt > $1.loggedAt }.compactMap { entry in
            guard let food = saved[entry.foodID], seen.insert(entry.foodID).inserted else { return nil }
            return Self(food: food, lastAmount: entry.unit == food.unit ? entry.amount : nil)
        }
    }
}
