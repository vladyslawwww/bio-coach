import Foundation
import SpindleAnalytics
import SpindleDomain

extension HistoricalAnalytics3DEngine.Input {
    /// Everything that is not named is empty.
    static func fixture(
        workouts: [WorkoutSession] = [],
        days: [DailyHealthSnapshot] = [],
        wellness: WellnessRoutineSnapshot = WellnessRoutineSnapshot(),
        measurements: MeasurementCheckInSnapshot = MeasurementCheckInSnapshot(),
        cardio: [ConditioningSession] = [],
        now: Date,
        calendar: Calendar
    ) -> Self {
        Self(
            workouts: workouts,
            healthSnapshots: days,
            wellnessSnapshot: wellness,
            measurements: measurements,
            cardio: cardio,
            referenceDate: now,
            calendar: calendar
        )
    }
}
