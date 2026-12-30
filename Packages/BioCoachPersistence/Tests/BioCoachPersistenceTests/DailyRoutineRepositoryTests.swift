import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("DailyRoutineRepository")
struct DailyRoutineRepositoryTests {
    @Test("Config updates, completions, zero-shame skips, clear, delete, and restore round-trip on disk")
    func filePersistenceAndReverseStates() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-daily-routine-\(UUID().uuidString)")
        let file = dir.appending(path: "daily-routine.json")
        defer { try? FileManager.default.removeItem(at: dir) }

        let repo = DailyRoutineRepository(file: file)
        let initial = try await repo.loadArchive()
        #expect(initial == .empty)

        let customConfig = try DailyRoutineConfig.standard.updatingItem(
            id: RoutineItemKind.bodyMeasurements.rawValue,
            cadenceDays: 7
        )
        let afterConfig = try await repo.saveConfig(customConfig)
        #expect(afterConfig.config.measurementCadenceDays == 7)

        let afterComplete = try await repo.markCompleted(itemID: "weighIn", dayID: "2026-04-12")
        #expect(afterComplete.override(for: "2026-04-12").completedItemIDs == ["weighIn"])

        let afterSkip = try await repo.markSkipped(itemID: "weighIn", dayID: "2026-04-12")
        #expect(afterSkip.override(for: "2026-04-12").completedItemIDs.isEmpty)
        #expect(afterSkip.override(for: "2026-04-12").skippedItemIDs == ["weighIn"])

        // Reload from a fresh repository instance pointing at the same file.
        let reloaded = try await DailyRoutineRepository(file: file).loadArchive()
        #expect(reloaded == afterSkip)

        let afterClear = try await repo.clearOverride(itemID: "weighIn", dayID: "2026-04-12")
        #expect(afterClear.dayOverrides["2026-04-12"] == nil)

        _ = try await repo.markCompleted(itemID: "eveningCloseout", dayID: "2026-04-12")
        let afterDelete = try await repo.deleteDayOverride(dayID: "2026-04-12")
        #expect(afterDelete.dayOverrides.isEmpty)

        // Restore previous archive (undo reverse state).
        let restored = try await repo.restoreArchive(afterSkip)
        #expect(restored == afterSkip)
    }
}
