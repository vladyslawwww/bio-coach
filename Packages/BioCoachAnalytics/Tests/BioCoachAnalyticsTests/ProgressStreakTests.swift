import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

struct ProgressStreakTests {
    @Test("AC-1 a missed day protects momentum across daylight saving without awarding extra days")
    func dailyGrace() throws {
        let track = try progress(offsets: [-5, -4, -2, -2, 1]).tracks.first { $0.id == "health" }
        let streak = try #require(track?.streak())
        #expect(track?.count == 3)
        #expect(streak.current == 3)
        #expect(streak.best == 3)
        #expect(streak.recent == [false, true, true, false, true, false, false])
        #expect(streak.isProtected)
    }

    @Test("AC-2 two missed days preserve the best and a new check-in starts a fresh run")
    func reentry() throws {
        let history = [-5, -4, -3]
        let paused = try progress(offsets: history).tracks.first { $0.id == "health" }?.streak()
        #expect(paused?.current == 0)
        #expect(paused?.best == 3)
        let back = try progress(offsets: history + [0]).tracks.first { $0.id == "health" }?.streak()
        #expect(back?.current == 1)
        #expect(back?.best == 3)
        #expect(back?.isProtected == false)
    }

    @Test("AC-3 training uses qualifying local weeks and counts a double session once")
    func weeklyGoal() throws {
        let report = try progress(offsets: [-21, -20, -14, -14, -7, -6, 0, 0, 1])
        let training = try #require(report.tracks.first)
        let streak = training.streak(workoutDaysPerWeek: 2)
        #expect(report.trainingDaysThisWeek == 1)
        #expect(streak.current == 2)
        #expect(streak.recent == [false, false, false, true, false, true, false])
        #expect(training.streak().current == 4)
        #expect(training.streak(workoutDaysPerWeek: 3).best == 0)
    }

    private func progress(offsets: [Int]) throws -> ProgressMilestones {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 12)))
        let dates = offsets.compactMap { calendar.date(byAdding: .day, value: $0, to: now) }
        let set = try ExerciseSetLog(
            exerciseName: "Row",
            loadKg: 20,
            reps: 6,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let mood = MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2)
        return ProgressMilestones(input: HistoricalAnalytics3DEngine.Input(
            workouts: dates.map { WorkoutSession(startedAt: $0, durationMinutes: 15, sets: [set]) },
            healthSnapshots: dates.map {
                DailyHealthSnapshot(
                    id: DailyHealthSnapshot.dayIdentifier(for: $0, calendar: calendar),
                    day: $0,
                    steps: 0,
                    activeEnergyKcal: 0,
                    mood: mood
                )
            },
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: now,
            calendar: calendar
        ))
    }

    @Test("Only days with reported calories count as food log days")
    func foodLogDays() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 12)))
        let fields: [Set<NutritionField>] = [[.calories], [.calories, .protein], [.protein]]
        let snapshots = fields.enumerated().map { index, reported in
            let day = now.addingTimeInterval(Double(-index) * 86400)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                nutrition: DailyNutrition(
                    caloriesKcal: 0,
                    proteinGrams: 40,
                    carbsGrams: 0,
                    fatGrams: 0,
                    targetCaloriesKcal: 2000,
                    targetProteinGrams: 150,
                    reportedFields: reported
                )
            )
        }
        let report = ProgressMilestones(input: HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: snapshots,
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: now,
            calendar: calendar
        ))
        #expect(report.tracks.first { $0.id == "nutrition" }?.count == 2)
    }
}
