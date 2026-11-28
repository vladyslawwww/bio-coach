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
}
