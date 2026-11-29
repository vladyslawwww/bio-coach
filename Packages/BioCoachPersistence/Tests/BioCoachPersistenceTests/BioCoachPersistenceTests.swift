import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("BioCoachPersistence Repository")
struct BioCoachPersistenceTests {
    @Test("InMemoryHealthSnapshotRepository supports upsert, fetch, and reverse-state delete")
    func roundTripUpsertAndDelete() async throws {
        let repo = InMemoryHealthSnapshotRepository()
        let snapshot = DailyHealthSnapshot(
            id: "2026-11-28",
            day: Date(timeIntervalSince1970: 1_760_000_000),
            steps: 7500,
            activeEnergyKcal: 420
        )

        try await repo.upsert(snapshot)
        let fetched = try await repo.fetch(id: "2026-11-28")
        #expect(fetched == snapshot)

        try await repo.delete(id: "2026-11-28")
        let deleted = try await repo.fetch(id: "2026-11-28")
        #expect(deleted == nil)
    }

    #if canImport(SwiftData)
        @Test("SwiftDataHealthSnapshotRepository reloads records across fresh container")
        func swiftDataUpsertAndReloadAcrossFreshContainer() async throws {
            let storeURL = makeTempStoreURL()
            defer { try? FileManager.default.removeItem(at: storeURL) }

            let sample = makeSampleSnapshot()

            // Session 1: persist record via initial container
            let container1 = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
            let repo1 = SwiftDataHealthSnapshotRepository(modelContainer: container1)
            try await repo1.upsert(sample)
            let fetched1 = try await repo1.fetch(id: "2026-11-28")
            #expect(fetched1 == sample)

            // Session 2: reload via a fresh container to verify disk persistence
            let container2 = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: storeURL)
            let repo2 = SwiftDataHealthSnapshotRepository(modelContainer: container2)
            let reloaded = try await repo2.fetch(id: "2026-11-28")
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
            let fetched = try await repo.fetch(id: "2026-11-28")
            #expect(fetched?.steps == 9500)
            #expect(fetched?.mood?.moodScore == 5)

            let all = try await repo.fetchAll()
            #expect(all.count == 1)

            // Delete (reverse state)
            try await repo.delete(id: "2026-11-28")
            let deleted = try await repo.fetch(id: "2026-11-28")
            #expect(deleted == nil)
            #expect(try await repo.fetchAll().isEmpty)
        }

        private func makeTempStoreURL() -> URL {
            FileManager.default.temporaryDirectory
                .appendingPathComponent("biocoach-test-\(UUID().uuidString).store")
        }

        private func makeSampleSnapshot() -> DailyHealthSnapshot {
            DailyHealthSnapshot(
                id: "2026-11-28",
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
                id: "2026-11-28",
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
