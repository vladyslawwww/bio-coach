import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("PillarCalendarEngine edge cases")
struct PillarCalendarEngineEdgeTests {
    private static func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    @Test("Handles extreme nutrition values without trapping and ignores same-day future workouts")
    func extremeNutritionAndSameDayFutureWorkout() throws {
        let cal = Self.utcCalendar()
        let morning = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 10, hour: 8)))
        let evening = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 10, hour: 18)))
        let set = try ExerciseSetLog(
            exerciseName: "Deadlift",
            loadKg: 140,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let extremeSnap = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: morning, calendar: cal),
            day: morning,
            steps: 8000,
            activeEnergyKcal: 400,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 22.5),
            nutrition: DailyNutrition(
                caloriesKcal: 2200,
                proteinGrams: 1e30,
                carbsGrams: 200,
                fatGrams: 60,
                targetCaloriesKcal: 2300,
                targetProteinGrams: 1e30
            ),
            mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2)
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [WorkoutSession(startedAt: evening, durationMinutes: 45, sets: [set])],
            healthSnapshots: [extremeSnap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: morning,
            calendar: cal
        )
        let day = PillarCalendarEngine.range(from: morning, to: morning, input: input)[0]
        #expect(day.detail(for: .physique)?.status == .met)
        #expect(day.detail(for: .physique)?.progress.isFinite == true)
        #expect(day.detail(for: .strength)?.status == .open)
    }
}
