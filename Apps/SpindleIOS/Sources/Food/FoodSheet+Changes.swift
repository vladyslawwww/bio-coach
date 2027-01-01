import Foundation
import SpindleDomain
import SpindlePersistence

/// Adding, correcting, deleting and undoing.
extension FoodSheet {
    func add(_ food: Food, amount: Double, margin: Double?, purpose: FoodPurpose) async throws {
        let entry = try FoodEntry(
            food: food,
            amount: amount,
            loggedAt: health.calendar.foodTime(on: pastDay ?? health.now(), now: health.now()),
            estimateMargin: margin
        )
        switch purpose {
        case .ingredient:
            health.dishIngredients.append(entry)
            path = [.dish]
        case .log:
            notice = try await .added(entry, health.log([entry], of: [food]))
            path = []
        }
        finder.query = ""
        finder.clear()
    }

    func addAgain(_ food: Food, amount: Double) {
        run { try await add(food, amount: amount, margin: nil, purpose: .log) }
    }

    func replace(_ old: FoodEntry, with new: FoodEntry, purpose: FoodPurpose) async throws {
        if purpose == .ingredient {
            health.dishIngredients = health.dishIngredients.map { $0.id == new.id ? new : $0 }
        } else {
            notice = try await .corrected(new, health.log([new]))
        }
        close(.correct(old, purpose))
    }

    func remove(_ entry: FoodEntry, purpose: FoodPurpose) {
        close(.correct(entry, purpose))
        if purpose == .ingredient {
            health.dishIngredients.removeAll { $0.id == entry.id }
        } else {
            delete(entry)
        }
    }

    func delete(_ entry: FoodEntry) {
        run { notice = try await .deleted(entry, health.deleteFoodEntry(id: entry.id)) }
    }

    /// Saves a food from the editor and goes on to its amount.
    func save(_ food: Food, from editor: FoodRoute, purpose: FoodPurpose) async throws {
        try await health.save(food)
        finder.clear()
        finder.query = ""
        close(editor) {
            // The amount screen that led here still shows the old numbers.
            if case .amount = path.last {
                path.removeLast()
            }
            path.append(.amount(food, purpose))
        }
    }

    func deleteFood(_ food: Food, purpose: FoodPurpose) {
        path = purpose == .ingredient ? [.dish] : []
        run { notice = try await .deleted(food, health.deleteFood(id: food.id)) }
    }

    func undo(_ change: FoodLogChange) {
        run { notice = try await health.undo(change) ? nil : .changedSince }
    }

    /// Leaves a screen, unless a second tap or the back button already did.
    private func close(_ route: FoodRoute, then next: () -> Void = {}) {
        guard path.last == route else { return }
        path.removeLast()
        next()
    }

    private func run(_ change: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await change()
            } catch {
                notice = .failed
            }
        }
    }
}
