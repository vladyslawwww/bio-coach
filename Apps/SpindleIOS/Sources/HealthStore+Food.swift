import Foundation
import SpindleDomain
import SpindlePersistence
import SpindleSync

extension HealthStore {
    func loadFoodLog() async {
        guard let foodRepository else {
            isFoodLogUnreadable = true
            return
        }
        do {
            foods = try await foodRepository.foods()
            foodEntries = try await foodRepository.entries(
                in: DateInterval(start: .distantPast, end: .distantFuture)
            )
            rebuildFoodDays()
            isFoodLogUnreadable = false
        } catch {
            isFoodLogUnreadable = true
            bannerMessage = "Could not load your food log. Nothing changed."
        }
    }

    /// The day's entries, oldest first.
    func foodEntries(on day: Date) -> [FoodEntry] {
        foodEntries.filter { calendar.isDate($0.loggedAt, inSameDayAs: day) }
            .sorted { ($0.loggedAt, $0.id.uuidString) < ($1.loggedAt, $1.id.uuidString) }
    }

    var recentFoods: [RecentFood] {
        RecentFood.list(from: foodEntries, foods: foods)
    }

    func food(barcode: String) -> Food? {
        foods.first { $0.barcodes.contains(barcode) }
    }

    /// Adds an entry or corrects the one with the same ID. Its food is saved too, so it is found next time.
    func log(_ entry: FoodEntry, of food: Food? = nil) async throws {
        let repository = try openFoodRepository()
        if let food, !foods.contains(food) {
            try await save(food)
        }
        try await repository.save(entry)
        foodEntries.removeAll { $0.id == entry.id }
        foodEntries.append(entry)
        rebuildFoodDays()
    }

    func deleteFoodEntry(id: UUID) async throws {
        try await openFoodRepository().deleteEntry(id: id)
        foodEntries.removeAll { $0.id == id }
        rebuildFoodDays()
    }

    /// Past entries keep the numbers they were logged with.
    func save(_ food: Food) async throws {
        let repository = try openFoodRepository()
        try await repository.save(food)
        foods = try await repository.foods()
    }

    func deleteFood(id: UUID) async throws {
        try await openFoodRepository().deleteFood(id: id)
        foods.removeAll { $0.id == id }
    }

    func importFitatu(_ export: FitatuExport) async throws {
        lastFoodImport = try await openFoodRepository().importHistory(
            export.entries, foods: export.foods, calendar: calendar
        )
        await loadFoodLog()
    }

    /// Returns what to tell the user when corrected days stayed.
    func undoFoodImport() async throws -> String? {
        guard let lastFoodImport else { throw FoodLogError.unavailable }
        let keptDays = try await openFoodRepository().undo(lastFoodImport)
        self.lastFoodImport = nil
        await loadFoodLog()
        return keptDays == 0
            ? nil : "Import undone. Days you corrected were kept: \(keptDays.formatted())."
    }

    func dayCount(_ entries: [FoodEntry]) -> Int {
        Set(entries.map { calendar.startOfDay(for: $0.loggedAt) }).count
    }

    /// Takes back a change. Foods it added are forgotten unless something else in the log uses them.
    func undo(_ change: FoodLogUndo) async throws {
        for id in change.remove {
            try await deleteFoodEntry(id: id)
        }
        for entry in change.restore {
            try await log(entry)
        }
        let used = Set(foodEntries.map(\.foodID))
        for id in change.forget where !used.contains(id) {
            try await deleteFood(id: id)
        }
    }

    private func openFoodRepository() throws -> FoodRepository {
        guard let foodRepository else { throw FoodLogError.unavailable }
        return foodRepository
    }

    private func rebuildFoodDays() {
        foodDays = Dictionary(grouping: foodEntries) { calendar.startOfDay(for: $0.loggedAt) }
            .map { day, eaten in
                DailyHealthSnapshot(
                    id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                    day: day,
                    steps: 0,
                    activeEnergyKcal: 0,
                    nutrition: DailyNutrition(foodLog: eaten, target: baseNutritionTarget),
                    hasMeasuredSteps: false,
                    hasMeasuredActiveEnergy: false
                )
            }
        rebuildSnapshots()
    }
}

/// How to put the food log back as it was. Small enough to keep with a chat message.
struct FoodLogUndo: Codable {
    static let kind = "restore_food_log"

    let remove: [UUID]
    let restore: [FoodEntry]
    let forget: [UUID]
}

enum FoodLogError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Spindle could not open its storage. Close the app and open it again."
    }
}
