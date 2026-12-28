import BioCoachSync
import Foundation

extension HealthStore {
    func loadFitatuHistory() async {
        guard let nutritionRepository else { return }
        do {
            csvSnapshots = try await nutritionRepository.fetchAll()
            rebuildSnapshots()
        } catch {
            bannerMessage = "Could not load Fitatu history."
        }
    }

    func importFitatuDays(_ days: [FitatuDailyNutrition]) async throws {
        let converted = days.map { $0.asDailyHealthSnapshot(timeZone: calendar.timeZone) }
        if let nutritionRepository {
            csvSnapshots = try await nutritionRepository.replace(with: converted)
        } else {
            csvSnapshots = HealthSnapshotMerger().merge(csvSnapshots + converted)
        }
        rebuildSnapshots()
    }

    func undoFitatuImport() async throws {
        guard let nutritionRepository else { return }
        csvSnapshots = try await nutritionRepository.undo()
        rebuildSnapshots()
    }
}
