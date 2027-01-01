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
        guard let span = calendar.dateInterval(of: .day, for: day) else { return [] }
        return foodEntries.filter { $0.loggedAt >= span.start && $0.loggedAt < span.end }
            .sorted { ($0.loggedAt, $0.id.uuidString) < ($1.loggedAt, $1.id.uuidString) }
    }

    func food(barcode: String) -> Food? {
        foods.first { $0.barcodes.contains(barcode) }
    }

    /// Adds entries or corrects those with the same ID. Foods not saved yet are saved with them.
    @discardableResult
    func log(_ entries: [FoodEntry], of foods: [Food] = []) async throws -> FoodLogChange {
        let new = foods.filter { !self.foods.contains($0) }
        return try await show(openFoodRepository().log(entries, of: new))
    }

    func deleteFoodEntry(id: UUID) async throws -> FoodLogChange {
        try await show(openFoodRepository().deleteEntry(id: id))
    }

    @discardableResult
    func save(_ food: Food) async throws -> FoodLogChange {
        try await show(openFoodRepository().save(food))
    }

    func deleteFood(id: UUID) async throws -> FoodLogChange {
        try await show(openFoodRepository().deleteFood(id: id))
    }

    /// Takes a change back. Returns false, and changes nothing, when it changed again since.
    func undo(_ change: FoodLogChange) async throws -> Bool {
        guard !isFoodLogUnreadable else { throw FoodLogError.unavailable }
        guard try await openFoodRepository().undo(change) else { return false }
        await loadFoodLog()
        return true
    }

    private func show(_ change: FoodLogChange) async throws -> FoodLogChange {
        if !change.foods.isEmpty {
            foods = try await openFoodRepository().foods()
        }
        foodEntries.removeAll { change.entries[$0.id] != nil }
        foodEntries += change.entries.values.compactMap(\.expected)
        rebuildFoodDays()
        return change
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

    private func openFoodRepository() throws -> FoodRepository {
        guard let foodRepository else { throw FoodLogError.unavailable }
        return foodRepository
    }

    private func rebuildFoodDays() {
        recentFoods = RecentFood.list(from: foodEntries, foods: foods)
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

enum FoodLogError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Spindle could not open its storage. Close the app and open it again."
    }
}
