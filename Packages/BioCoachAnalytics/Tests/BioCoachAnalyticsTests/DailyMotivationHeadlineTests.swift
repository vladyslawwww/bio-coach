import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Daily motivation headline")
struct DailyMotivationHeadlineTests {
    @Test("The headline names the streak from its second week")
    func headlineNamesSecondWeek() throws {
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        func headline(weeks: Int) -> String {
            let workouts = (0 ..< weeks).map { week in
                WorkoutSession(
                    startedAt: reference.addingTimeInterval(Double(-7 * week) * 86400),
                    durationMinutes: 45,
                    sets: [set]
                )
            }
            return DailyMotivationSnapshot.build(
                input: HistoricalAnalytics3DEngine.Input(
                    workouts: workouts,
                    healthSnapshots: [],
                    wellnessSnapshot: WellnessRoutineSnapshot(),
                    measurements: MeasurementCheckInSnapshot(),
                    referenceDate: reference,
                    calendar: calendar
                ),
                goals: ProgressGoals(workoutDaysPerWeek: 1)
            ).motivationHeadline
        }
        #expect(headline(weeks: 1) == "Weekly training goal complete")
        #expect(headline(weeks: 2) == "Weekly goal hit · 2-week streak")
    }
}
