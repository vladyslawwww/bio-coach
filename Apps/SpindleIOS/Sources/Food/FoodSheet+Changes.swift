import Foundation
import SpindleDomain

/// Adding, correcting, deleting and undoing.
extension FoodSheet {
    /// Now on today, and the same time of day on a day filled in later.
    private var loggingTime: Date {
        let now = health.now()
        let time = health.calendar.dateComponents([.hour, .minute, .second], from: now)
        return health.calendar.isDate(day, inSameDayAs: now) ? now
            : health.calendar.date(
                bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: time.second ?? 0, of: day
            ) ?? day
    }

    func add(_ food: Food, amount: Double, margin: Double?, purpose: FoodPurpose) async throws {
        let entry = try FoodEntry(food: food, amount: amount, loggedAt: loggingTime, estimateMargin: margin)
        switch purpose {
        case .ingredient:
            health.dishIngredients.append(entry)
            path = [.dish]
        case .log:
            try await health.log(entry, of: food)
            path = []
            notice = .added(entry)
        }
        finder.query = ""
        finder.clear()
    }

    func addAgain(_ recent: RecentFood) {
        run { try await add(recent.food, amount: recent.lastAmount, margin: nil, purpose: .log) }
    }

    func replace(_ old: FoodEntry, with new: FoodEntry, purpose: FoodPurpose) async throws {
        if purpose == .ingredient {
            health.dishIngredients = health.dishIngredients.map { $0.id == new.id ? new : $0 }
        } else {
            try await health.log(new)
            notice = .corrected(from: old, to: new)
        }
        path.removeLast()
    }

    func remove(_ entry: FoodEntry, purpose: FoodPurpose) {
        path.removeLast()
        if purpose == .ingredient {
            health.dishIngredients.removeAll { $0.id == entry.id }
        } else {
            delete(entry)
        }
    }

    func delete(_ entry: FoodEntry) {
        run {
            try await health.deleteFoodEntry(id: entry.id)
            notice = .deleted(entry)
        }
    }

    func undo(_ undone: FoodNotice) {
        run {
            switch undone {
            case let .added(entry): try await health.deleteFoodEntry(id: entry.id)
            case let .corrected(old, _): try await health.log(old)
            case let .deleted(entry): try await health.log(entry)
            case .failed: break
            }
            notice = nil
        }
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
