import BioCoachDomain
import Foundation
import Testing

@Suite("Caffeine history")
struct CaffeineHistoryTests {
    @Test("AC-2 Caffeine history sorts recorded servings chronologically")
    func caffeineHistorySortsByLoggedTime() throws {
        let earlierTime = Date(timeIntervalSince1970: 1_760_000_000)
        let laterTime = earlierTime.addingTimeInterval(3600)
        let earlier = try CaffeineIntakeLog(
            milligrams: 120,
            source: .v60Filter,
            loggedAt: earlierTime
        )
        let later = try CaffeineIntakeLog(
            milligrams: 150,
            source: .preWorkout,
            loggedAt: laterTime
        )
        let snapshot = WellnessRoutineSnapshot(caffeineLogs: [later, earlier])

        #expect(snapshot.allCaffeineLogs.map(\.loggedAt) == [earlierTime, laterTime])
    }
}
