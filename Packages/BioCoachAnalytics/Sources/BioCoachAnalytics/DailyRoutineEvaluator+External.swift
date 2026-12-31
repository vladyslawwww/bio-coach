public import BioCoachDomain
public import Foundation

public extension DailyRoutineEvaluator {
    /// Evaluates from saved routine and wellness files alone, so widgets can use it while the app is closed.
    /// Steps that need health or training data stay due, so a slot reported as finished really is.
    static func evaluateWithoutHealthData(
        archive: DailyRoutineArchive,
        wellness: WellnessRoutineSnapshot,
        referenceDate: Date,
        calendar: Calendar
    ) -> DailyRoutineEvaluation {
        evaluate(archive: archive, input: .init(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: wellness,
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: referenceDate,
            calendar: calendar
        ))
    }
}
