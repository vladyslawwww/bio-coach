import Foundation
import SpindleDomain
import SpindlePersistence
import SpindleSync

extension HealthStore {
    func loadFoodLog() async {
        guard let foodRepository else { return }
        do {
            let everything = DateInterval(start: .distantPast, end: .distantFuture)
            let entries = try await foodRepository.entries(in: everything)
            foodDays = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.loggedAt) }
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
        } catch {
            bannerMessage = "Could not load your food log. Nothing changed."
        }
    }

    func importFitatu(_ export: FitatuExport) async throws {
        guard let foodRepository else { throw FoodLogError.unavailable }
        lastFoodImport = try await foodRepository.importHistory(
            export.entries, foods: export.foods, calendar: calendar
        )
        await loadFoodLog()
    }

    /// Returns what to tell the user when corrected days stayed.
    func undoFoodImport() async throws -> String? {
        guard let foodRepository, let lastFoodImport else { throw FoodLogError.unavailable }
        let keptDays = try await foodRepository.undo(lastFoodImport)
        self.lastFoodImport = nil
        await loadFoodLog()
        return keptDays == 0
            ? nil : "Import undone. Days you corrected were kept: \(keptDays.formatted())."
    }

    func dayCount(_ entries: [FoodEntry]) -> Int {
        Set(entries.map { calendar.startOfDay(for: $0.loggedAt) }).count
    }
}

enum FoodLogError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Spindle could not open its storage. Close the app and open it again."
    }
}
