import Foundation
import SpindleDomain
import SpindlePersistence

/// Adding, correcting, deleting and undoing.
extension FoodSheet {
    func add(_ food: Food, amount: Double, margin: Double?, purpose: FoodPurpose) async throws {
        let now = health.now()
        let entry = try FoodEntry(
            food: food,
            amount: amount,
            loggedAt: health.calendar.foodTime(on: pastDay ?? now, now: now),
            estimateMargin: margin
        )
        switch purpose {
        case .ingredient:
            health.dishIngredients.append(entry)
            path = [.dish]
        case .log:
            notice = try await .added(entry, health.log([entry], of: [food]))
            if !path.isEmpty {
                path = []
                shieldList()
            }
        }
        finder.query = ""
        finder.clear()
    }

    func addAgain(_ food: Food, amount: Double) {
        let now = ContinuousClock.now
        guard
            isListInteractive,
            !isAddingAgain,
            lastAddAgain.map({ $0.duration(to: now) >= .milliseconds(600) }) ?? true
        else { return }
        isAddingAgain = true
        lastAddAgain = now
        run {
            defer { isAddingAgain = false }
            try await add(food, amount: amount, margin: nil, purpose: .log)
        }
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
        close(.correct(entry, purpose)) {
            if purpose == .ingredient {
                health.dishIngredients.removeAll { $0.id == entry.id }
            } else {
                delete(entry)
            }
        }
    }

    func delete(_ entry: FoodEntry) {
        run {
            let change = try await health.deleteFoodEntry(id: entry.id)
            if !change.isEmpty {
                notice = .deleted(entry, change)
            }
        }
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

    func deleteFood(_ food: Food, from editor: FoodRoute, purpose: FoodPurpose) {
        close(editor) {
            path = purpose == .ingredient ? [.dish] : []
            run {
                let change = try await health.deleteFood(id: food.id)
                if !change.isEmpty {
                    notice = .deleted(food, change)
                }
            }
        }
    }

    func undo(_ change: FoodLogChange) {
        guard isListInteractive, notice?.undo == change else { return }
        // Keeping the bar briefly and shielding the list stops a second tap from hitting a row underneath.
        notice = .undone
        shieldList()
        run {
            if try await health.undo(change) {
                finder.clear()
            } else {
                notice = .changedSince
            }
        }
    }

    /// Leaves a screen, unless a second tap or the back button already did.
    private func close(_ route: FoodRoute, then next: () -> Void = {}) {
        guard path.last == route else { return }
        path.removeLast()
        next()
        if path.isEmpty {
            shieldList()
        }
    }

    /// Blocks taps on the underlying list briefly while a pushed screen pops or an undo bar shrinks.
    func shieldList() {
        isListInteractive = false
        listShield += 1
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
