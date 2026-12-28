import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Test func anObservedDifferenceOfTwentyPointsMeetsTheThreshold() throws {
    let first = Date(timeIntervalSince1970: 1_760_000_000)
    let snapshots = (0 ... 10).map { index in
        let day = first + Double(index * 86400)
        return DailyHealthSnapshot(
            id: String(index),
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7, bedtimeHour24: index < 5 ? 24 : 22),
            workouts: index == 1 ? [] : [WorkoutSession(startedAt: day, durationMinutes: 30, sets: [])]
        )
    }
    let finding = try #require(CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: snapshots))
    #expect(finding.sampleSize == 10)
    #expect(finding.effectDelta == 0.2)
}
