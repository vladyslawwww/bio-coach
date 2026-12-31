public import BioCoachDomain
public import Foundation

public extension DailyRoutineEvaluator {
    /// Enabled steps that logged water, caffeine or supplements complete today. Needs no health or
    /// training data, so widgets can use it while the app is closed.
    static func itemsCompletedByWellness(
        archive: DailyRoutineArchive,
        wellness: WellnessRoutineSnapshot,
        referenceDate: Date,
        calendar: Calendar
    ) -> [RoutineItem] {
        evaluate(archive: archive, input: .init(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: wellness,
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: referenceDate,
            calendar: calendar
        )).items.filter { $0.status == .completedAuto }.map(\.item)
    }
}
