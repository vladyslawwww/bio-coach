import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Test func observedPatternIgnoresGapsInHistory() {
    let initial = Date(timeIntervalSince1970: 1_760_000_000)
    let snapshots = (0 ..< 7).map { index in
        let day = initial.addingTimeInterval(Double(index * 2) * 86400)
        let late = index.isMultiple(of: 2)
        return DailyHealthSnapshot(
            id: String(index),
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7, bedtimeHour24: late ? 24 : 22),
            workouts: late ? [WorkoutSession(startedAt: day, durationMinutes: 40, sets: [])] : []
        )
    }
    #expect(CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: snapshots) == nil)
}
