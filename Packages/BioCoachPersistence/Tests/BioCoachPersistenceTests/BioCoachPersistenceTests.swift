import BioCoachDomain
import Foundation
import Testing

// WHITEBOX: Inject simulated save failure to verify SwiftDataHealthSnapshotRepository rollback behavior
@testable import BioCoachPersistence

private enum SimulatedPersistenceError: Error {
    case diskFull
}

@Suite("BioCoachPersistence Repository")
struct BioCoachPersistenceTests {
    @Test("InMemoryHealthSnapshotRepository supports upsert, fetch, and reverse-state delete")
    func roundTripUpsertAndDelete() async throws {
        let repo = InMemoryHealthSnapshotRepository()
        let snapshot = DailyHealthSnapshot(
            id: "2025-10-09",
            day: Date(timeIntervalSince1970: 1_760_000_000),
            steps: 7500,
            activeEnergyKcal: 420
        )

        try await repo.upsert(snapshot)
        let fetched = try await repo.fetch(id: "2025-10-09")
        #expect(fetched == snapshot)

        try await repo.delete(id: "2025-10-09")
        let deleted = try await repo.fetch(id: "2025-10-09")
        #expect(deleted == nil)
    }

    #if canImport(SwiftData)
        @Test("FAC-3 health snapshots use a per-app on-device store")
        func healthStoreIsDeviceLocal() throws {
            let container = try SwiftDataHealthSnapshotRepository.makeDefaultContainer(inMemoryOnly: true)
            let configuration = try #require(container.configurations.first)
            #expect(configuration.groupAppContainerIdentifier == nil)
            #expect(configuration.cloudKitContainerIdentifier == nil)
        }

        @Test("SwiftDataHealthSnapshotRepository reloads records across fresh container")
        func swiftDataUpsertAndReloadAcrossFreshContainer() async throws {
            let storeURL = makeTempStoreURL()
            defer { try? FileManager.default.removeItem(at: storeURL) }

            let sample = makeSampleSnapshot()

            // Session 1: persist record via initial container
            let container1 = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
            let repo1 = SwiftDataHealthSnapshotRepository(modelContainer: container1)
            try await repo1.upsert(sample)
            let fetched1 = try await repo1.fetch(id: "2025-10-09")
            #expect(fetched1 == sample)

            // Session 2: reload via a fresh container to verify disk persistence
            let container2 = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
            let repo2 = SwiftDataHealthSnapshotRepository(modelContainer: container2)
            let reloaded = try await repo2.fetch(id: "2025-10-09")
            #expect(reloaded == sample)
        }

        @Test("SwiftDataHealthSnapshotRepository supports editing, fetchAll, and reverse delete")
        func swiftDataEditAndDeleteLifecycle() async throws {
            let storeURL = makeTempStoreURL()
            defer { try? FileManager.default.removeItem(at: storeURL) }

            let container = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
            let repo = SwiftDataHealthSnapshotRepository(modelContainer: container)
            try await repo.upsert(makeSampleSnapshot())

            // Edit and verify update
            let updated = makeUpdatedSnapshot()
            try await repo.upsert(updated)
            let fetched = try await repo.fetch(id: "2025-10-09")
            #expect(fetched?.steps == 9500)
            #expect(fetched?.mood?.moodScore == 5)

            let all = try await repo.fetchAll()
            #expect(all.count == 1)

            // Delete (reverse state)
            try await repo.delete(id: "2025-10-09")
            let deleted = try await repo.fetch(id: "2025-10-09")
            #expect(deleted == nil)
            #expect(try await repo.fetchAll().isEmpty)

            try await repo.upsert(updated)
            let reopened = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
            let restored = SwiftDataHealthSnapshotRepository(modelContainer: reopened)
            #expect(try await restored.fetch(id: updated.id) == updated)
        }

        @Test("AC-2: SwiftDataHealthSnapshotRepository rolls back failed upsert and delete writes")
        func swiftDataRollsBackFailedWrites() async throws {
            let storeURL = makeTempStoreURL()
            defer { try? FileManager.default.removeItem(at: storeURL) }

            let container = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
            let repo = SwiftDataHealthSnapshotRepository(modelContainer: container)

            let initial = makeSampleSnapshot()
            try await repo.upsert(initial)

            // 1. Failing upsert must roll back pending edits and inserts
            await repo.setSaveOperation { _ in throw SimulatedPersistenceError.diskFull }
            let failedEdit = makeUpdatedSnapshot()
            await #expect(throws: SimulatedPersistenceError.diskFull) {
                try await repo.upsert(failedEdit)
            }
            let failedInsert = DailyHealthSnapshot(
                id: "2025-10-10",
                day: Date(timeIntervalSince1970: 1_760_086_400),
                steps: 1200,
                activeEnergyKcal: 100
            )
            await #expect(throws: SimulatedPersistenceError.diskFull) {
                try await repo.upsert(failedInsert)
            }

            // 2. Subsequent successful save of an unrelated record must NOT commit rolled-back writes
            await repo.setSaveOperation { try $0.save() }
            let unrelated = DailyHealthSnapshot(
                id: "2025-10-11",
                day: Date(timeIntervalSince1970: 1_760_172_800),
                steps: 5000,
                activeEnergyKcal: 300
            )
            try await repo.upsert(unrelated)

            let stillInitial = try await repo.fetch(id: "2025-10-09")
            #expect(stillInitial == initial)
            #expect(try await repo.fetch(id: "2025-10-10") == nil)
            #expect(try await repo.fetch(id: "2025-10-11") == unrelated)

            // 3. Failing delete must roll back so a subsequent save keeps the record intact
            await repo.setSaveOperation { _ in throw SimulatedPersistenceError.diskFull }
            await #expect(throws: SimulatedPersistenceError.diskFull) {
                try await repo.delete(id: "2025-10-09")
            }

            await repo.setSaveOperation { try $0.save() }
            try await repo.upsert(unrelated)
            let preserved = try await repo.fetch(id: "2025-10-09")
            #expect(preserved == initial)
        }

        private func makeTempStoreURL() -> URL {
            FileManager.default.temporaryDirectory
                .appendingPathComponent("biocoach-test-\(UUID().uuidString).store")
        }

        private func makeSampleSnapshot() -> DailyHealthSnapshot {
            DailyHealthSnapshot(
                id: "2025-10-09",
                day: Date(timeIntervalSince1970: 1_760_000_000),
                steps: 8200,
                activeEnergyKcal: 520,
                sleep: SleepRecord(durationHours: 8.0, bedtimeHour24: 22.5),
                nutrition: DailyNutrition(
                    caloriesKcal: 2300,
                    proteinGrams: 165,
                    carbsGrams: 240,
                    fatGrams: 70,
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 160,
                    source: .fitatuViaHealthKit
                ),
                mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
                heart: HeartMetrics(restingHeartRateBpm: 55.0, hrvMilliseconds: 65.0)
            )
        }

        private func makeUpdatedSnapshot() -> DailyHealthSnapshot {
            DailyHealthSnapshot(
                id: "2025-10-09",
                day: Date(timeIntervalSince1970: 1_760_000_000),
                steps: 9500,
                activeEnergyKcal: 610,
                sleep: SleepRecord(durationHours: 8.0, bedtimeHour24: 22.5),
                mood: MoodCheckIn(moodScore: 5, energyScore: 5, stressScore: 1),
                heart: HeartMetrics(restingHeartRateBpm: 55.0, hrvMilliseconds: 65.0)
            )
        }
    #endif
}
