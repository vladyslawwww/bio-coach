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

    @Test("Scoped undo preserves unrelated later edits and concurrent writers never lose updates")
    func scopedUndoAndConcurrentWriters() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-daily-routine-concurrent-\(UUID().uuidString)")
        let file = dir.appending(path: "daily-routine.json")
        defer { try? FileManager.default.removeItem(at: dir) }

        let writerA = DailyRoutineRepository(file: file)
        let writerB = DailyRoutineRepository(file: file)

        // Complete weighIn, then skip caffeineLog, then scoped-undo weighIn only.
        _ = try await writerA.markCompleted(itemID: "weighIn", dayID: "2026-04-12")
        _ = try await writerB.markSkipped(itemID: "caffeineLog", dayID: "2026-04-12")
        let undone = try await writerA.replaceItemStatus(
            itemID: "weighIn",
            dayID: "2026-04-12",
            to: .open,
            ifCurrent: .completed
        )
        #expect(undone)
        let afterUndo = try await writerA.loadArchive().override(for: "2026-04-12")
        #expect(afterUndo.completedItemIDs.isEmpty)
        #expect(afterUndo.skippedItemIDs == ["caffeineLog"])

        // Concurrent writers targeting distinct items across 20 trials must never lose updates.
        for trial in 0 ..< 20 {
            let dayID = String(format: "2026-05-%02d", trial + 1)
            async let first = writerA.markCompleted(itemID: "weighIn", dayID: dayID)
            async let second = writerB.markSkipped(itemID: "caffeineLog", dayID: dayID)
            _ = try await (first, second)
            let combined = try await writerA.loadArchive().override(for: dayID)
            #expect(combined.completedItemIDs == ["weighIn"])
            #expect(combined.skippedItemIDs == ["caffeineLog"])
        }
    }

    @Test("Symlinked missing parents share one lock and patch undo keeps sibling edits")
    func symlinkedParentConcurrencyAndFieldScopedConfigUndo() async throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-daily-symlink-\(UUID().uuidString)")
        let realDir = root.appending(path: "real")
        let linkDir = root.appending(path: "link")
        try FileManager.default.createDirectory(at: realDir, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linkDir, withDestinationURL: realDir)
        defer { try? FileManager.default.removeItem(at: root) }

        for trial in 0 ..< 15 {
            let sub = "trial-\(trial)"
            let realFile = realDir.appending(path: "\(sub)/daily-routine.json")
            let linkFile = linkDir.appending(path: "\(sub)/daily-routine.json")
            let writerA = DailyRoutineRepository(file: realFile)
            let writerB = DailyRoutineRepository(file: linkFile)
            async let first = writerA.markCompleted(itemID: "weighIn", dayID: "2026-06-01")
            async let second = writerB.markSkipped(itemID: "caffeineLog", dayID: "2026-06-01")
            _ = try await (first, second)
            let combined = try await writerA.loadArchive().override(for: "2026-06-01")
            #expect(combined.completedItemIDs == ["weighIn"])
            #expect(combined.skippedItemIDs == ["caffeineLog"])
        }

        let repo = DailyRoutineRepository(file: nil)
        let base = try await repo.loadArchive().config
        let caffeineEdited = try base.updatingItem(id: RoutineItemKind.caffeineLog.rawValue, cadenceDays: 7)
        _ = try await repo.saveConfig(caffeineEdited)
        let caffeinePatch = DailyRoutineConfigPatch.diff(from: base, to: caffeineEdited)

        let weighInEdited = try caffeineEdited.updatingItem(
            id: RoutineItemKind.weighIn.rawValue,
            cadenceDays: 2
        )
        _ = try await repo.saveConfig(weighInEdited)

        // Undoing caffeine edit must succeed while preserving the later weighIn edit.
        let reverted = try await repo.revertConfigPatch(caffeinePatch)
        #expect(reverted)
        let afterRevert = try await repo.loadArchive().config
        #expect(afterRevert.item(kind: .caffeineLog)?.cadenceDays == 1)
        #expect(afterRevert.item(kind: .weighIn)?.cadenceDays == 2)

        // Re-applying the stale patch must fail because caffeine is no longer 7.
        #expect(try await !repo.revertConfigPatch(caffeinePatch))
    }
}
