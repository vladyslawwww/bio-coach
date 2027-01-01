import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("What fills each pillar")
struct PillarRulesTests {
    /// 2025-10-09 08:53 UTC, a Thursday.
    private let now = Date(timeIntervalSince1970: 1_760_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    private func day(_ offset: Int) -> Date {
        now.addingTimeInterval(Double(offset) * 86400)
    }

    private func snapshot(
        _ offset: Int,
        steps: Int? = nil,
        sleep: SleepRecord? = nil,
        food: (protein: Double, calories: Int)? = nil,
        fields: Set<NutritionField> = [.protein, .calories],
        mood: MoodCheckIn? = nil
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day(offset), calendar: calendar),
            day: calendar.startOfDay(for: day(offset)),
            steps: steps ?? 0,
            activeEnergyKcal: 0,
            sleep: sleep,
            nutrition: food.map {
                DailyNutrition(
                    caloriesKcal: $0.calories,
                    proteinGrams: $0.protein,
                    carbsGrams: 0,
                    fatGrams: 0,
                    targetCaloriesKcal: 2000,
                    targetProteinGrams: 100,
                    reportedFields: fields
                )
            },
            mood: mood,
            hasMeasuredSteps: steps != nil
        )
    }

    private func workout(_ offset: Int, sets: Int = 3) throws -> WorkoutSession {
        try WorkoutSession(
            startedAt: day(offset).addingTimeInterval(-3600),
            durationMinutes: 30,
            sets: (0 ..< sets).map { _ in
                try ExerciseSetLog(
                    exerciseName: "Squat",
                    loadKg: 60,
                    reps: 8,
                    rir: 2,
                    mindMuscleConnection: 3,
                    perceivedTension: 3
                )
            }
        )
    }

    private func today(
        _ pillar: PillarKind,
        _ snapshots: [DailyHealthSnapshot] = [],
        workouts: [WorkoutSession] = [],
        water: [WaterIntakeLog] = []
    ) throws -> PillarDayDetail {
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: workouts,
            healthSnapshots: snapshots,
            wellnessSnapshot: WellnessRoutineSnapshot(waterLogs: water),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: now,
            calendar: calendar
        )
        return try #require(
            PillarCalendarEngine.range(from: now, to: now, input: input).first?.detail(for: pillar)
        )
    }

    @Test("Food counts only what is tracked, each part the same")
    func foodParts() throws {
        #expect(try today(.food).parts.isEmpty)

        let protein = try today(.food, [snapshot(0, food: (85, 0), fields: [.protein])])
        #expect(protein.parts.map(\.title) == ["Protein"])
        #expect(protein.status == .met)

        let water = try WaterIntakeLog(amountMillilitres: 750, loggedAt: now)
        let all = try today(.food, [snapshot(0, food: (85, 900))], water: [water])
        #expect(all.parts.map(\.title) == ["Protein", "Calories", "Water"])
        let shares = all.parts.map(\.progress)
        #expect(abs(all.progress - shares.reduce(0, +) / 3) < 0.0001)
        #expect(shares[0] == 1)
        #expect(abs(shares[1] - 0.5) < 0.0001)
        #expect(all.status == .partial)
        #expect(all.actualSummary == "\(900.formatted()) of \(2000.formatted()) kcal")
    }

    @Test("Something logged in the last four weeks still counts today, and not a day longer")
    func trackedWindow() throws {
        let recent = try today(.food, [snapshot(-27, food: (100, 2000))])
        #expect(recent.parts.map(\.reading) == ["No food yet", "No food yet"])
        #expect(recent.progress == 0)
        #expect(try today(.food, [snapshot(-28, food: (100, 2000))]).parts.isEmpty)
    }

    @Test("Calories are met within a tenth of the target on either side", arguments: [
        (1799, false), (1800, true), (2200, true), (2201, false),
    ])
    func calorieRange(eaten: Int, isMet: Bool) throws {
        let food = try today(.food, [snapshot(0, food: (100, eaten))])
        #expect(food.parts.last?.isMet == isMet)
        #expect((food.parts.last?.progress ?? 0) > 0.99)
    }

    @Test("Steps without a measurement are unknown, not zero")
    func unmeasuredSteps() throws {
        #expect(try today(.movement, [snapshot(0)]).parts.isEmpty)
        let none = try today(.movement, [snapshot(0, steps: 0)])
        #expect(none.parts.count == 1)
        #expect(none.progress == 0)
        #expect(try today(.movement, [snapshot(0, steps: 3500)]).progress == 0.5)
    }

    @Test("One set is not a session, and a week with enough sessions is done")
    func strength() throws {
        let oneSet = try today(.strength, workouts: [workout(0, sets: 1)])
        #expect(oneSet.status == .open)
        #expect(oneSet.actualSummary == "1 of 3 sets")

        let session = try today(.strength, workouts: [workout(0)])
        #expect(session.status == .met)
        #expect(session.actualSummary == "3 working sets, 1 of 4 this week")

        // Monday only, so Thursday is neither trained nor a recovery day.
        let week = try today(.strength, workouts: [workout(-3), workout(-4)])
        #expect(week.status == .open)
        #expect(week.progress == 0.25)
        #expect(week.actualSummary == "1 of 4 this week")
    }

    @Test("A bad day fills Mind as much as a good one, and sleep data never does")
    func mind() throws {
        let low = MoodCheckIn(moodScore: 1, energyScore: 1, stressScore: 5)
        #expect(try today(.mind, [snapshot(0, mood: low)]).status == .met)
        let night = SleepRecord(durationHours: 8, bedtimeHour24: 23)
        #expect(try today(.mind, [snapshot(0, sleep: night)]).parts.isEmpty)
        #expect(try today(.mind, [snapshot(-3, mood: low)]).actualSummary == "No check-in yet")
    }

    @Test("Bedtime is compared with the user's own usual, across midnight", arguments: [
        (23.5, 1.0, "Bed at your usual time"), (24.5, 1.0, "Bed 1 h from your usual"),
        (25.5, 0.5, "Bed 2 h from your usual"), (1.5, 0.5, "Bed 2 h from your usual"),
    ])
    func bedtime(hour: Double, progress: Double, reading: String) throws {
        func nights(_ count: Int) -> [DailyHealthSnapshot] {
            (1 ... count).map {
                snapshot(-$0, sleep: SleepRecord(durationHours: 7, bedtimeHour24: 23.5))
            }
        }
        let tonight = snapshot(0, sleep: SleepRecord(durationHours: 7, bedtimeHour24: hour))
        let known = try today(.sleep, nights(5) + [tonight])
        #expect(known.parts.last?.reading == reading)
        #expect(known.parts.last?.progress == progress)
        #expect(known.progress == (1 + progress) / 2)
        #expect(try today(.sleep, nights(4) + [tonight]).parts.map(\.title) == ["Hours"])
    }

    @Test("Averages leave out days and pillars with nothing to go by")
    func averages() {
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [snapshot(-2, steps: 7000), snapshot(0, steps: 3500)],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: now,
            calendar: calendar
        )
        let days = PillarCalendarEngine.range(from: day(-6), to: now, input: input)
        #expect(PillarCalendarEngine.averages(of: days) == [.movement: 0.75])
    }
}
