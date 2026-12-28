import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Test("Pairs a wake-day sleep record with that day's training")
func wakeDayPattern() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let snapshots = (0 ... 6).map { index in
        let day = Date(timeIntervalSince1970: Double(index) * 86400)
        let workouts = index < 3 ? [WorkoutSession(startedAt: day, durationMinutes: 30, sets: [])] : []
        return DailyHealthSnapshot(
            id: String(index),
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(
                durationHours: 7,
                bedtimeHour24: index < 3 ? 22 : 24,
                attributedToWakeDay: true
            ),
            workouts: workouts
        )
    }
    let finding = CausalityCorrelationEngine(calendar: calendar)
        .analyzeLateBedtimeGymSkip(snapshots: snapshots)
    #expect(finding?.sampleSize == 6)
    #expect(finding?.effectDelta == 1)
}
