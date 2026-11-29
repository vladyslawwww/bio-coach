import BioCoachSync
import Foundation

extension HealthStore {
    func loadFitatuHistory() async {
        guard sourceConnections.shouldSyncFitatu, let nutritionRepository else { return }
        do {
            csvSnapshots = try await nutritionRepository.fetchAll()
        } catch {
            bannerMessage = "Could not load Fitatu imports."
        }
    }

    func importFitatu(_ days: [FitatuDailyNutrition]) async throws {
        guard sourceConnections.shouldSyncFitatu else { throw HealthSyncError.authorizationDenied }
        guard let nutritionRepository else { throw CocoaError(.fileWriteNoPermission) }
        let snapshots = days.map { $0.asDailyHealthSnapshot(timeZone: calendar.timeZone) }
        csvSnapshots = try await nutritionRepository.replace(with: snapshots)
        rebuildSnapshots()
    }

    func undoFitatuImport() async throws {
        guard let nutritionRepository else { throw CocoaError(.fileWriteNoPermission) }
        csvSnapshots = try await nutritionRepository.undo()
        rebuildSnapshots()
    }
}
