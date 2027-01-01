public import Foundation
public import SpindleDomain

public extension DailyRoutineEvaluator {
    /// Evaluates from saved routine, wellness and measurement files alone, so widgets can use it while the
    /// app is closed.
    /// Steps that need health or training data stay due, so a slot reported as finished really is.
    static func evaluateWithoutHealthData(
        archive: DailyRoutineArchive,
        wellness: WellnessRoutineSnapshot,
        measurements: MeasurementCheckInSnapshot,
        referenceDate: Date,
        calendar: Calendar
    ) -> DailyRoutineEvaluation {
        evaluate(archive: archive, input: .init(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: wellness,
            measurements: measurements,
            cardio: [],
            referenceDate: referenceDate,
            calendar: calendar
        ))
    }
}
