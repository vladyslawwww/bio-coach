import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Personal recap edge cases and mutation boundaries")
struct PersonalRecapCoverageTests {
    private static var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .gmt
        return cal
    }

    private static func date(_ month: Int, _ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12)))
    }

    private static func set(_ name: String, kg: Double, isWarmup: Bool = false) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: kg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            isWarmup: isWarmup
        )
    }

    private static func checkIn(
        _ value: Double,
        month: Int,
        day: Int,
        kind: BodyMeasurementKind = .weight
    ) throws -> MeasurementCheckIn {
        let when = try Self.date(month, day)
        let id = UUID()
        let reading = try BodyMeasurementReading(
            checkInID: id,
            kind: kind,
            value: value,
            recordedAt: when,
            source: .manualEntry
        )
        return MeasurementCheckIn(id: id, scheduledAt: when, readings: [reading])
    }

    @Test("AC-2: bar clamping and short titles match spec")
    func barClampingAndShortTitles() {
        let lowBar = PersonalRecap.Bar(id: "lo", label: "L", valueText: "0", fill: -0.4, pillar: .food)
        let highBar = PersonalRecap.Bar(id: "hi", label: "H", valueText: "1", fill: 1.8, pillar: .sleep)
        #expect(lowBar.fill == 0)
        #expect(highBar.fill == 1)
        #expect(
            PersonalRecap.Kind.allCases.map(\.shortTitle) == ["Week", "Month", "Quarter", "Year", "Milestone"]
        )
    }

    @Test("AC-2: heaviest working set ignores warmups and waist goals use smaller/larger wording")
    func heaviestSetAndWaistWording() throws {
        let now = try Self.date(11, 25)
        let workouts = try [
            WorkoutSession(
                startedAt: Self.date(11, 2),
                durationMinutes: 50,
                sets: [Self.set("Squat", kg: 200, isWarmup: true), Self.set("Squat", kg: 100)]
            ),
            WorkoutSession(
                startedAt: Self.date(11, 8),
                durationMinutes: 50,
                sets: [Self.set("Squat", kg: 110)]
            ),
            WorkoutSession(
                startedAt: Self.date(11, 15),
                durationMinutes: 50,
                sets: [Self.set("Squat", kg: 105)]
            ),
        ]
        let waistGoal = try BodyGoal(
            measure: .waist, start: 90, startedOn: Self.date(11, 1), target: 82, pacePerWeek: 0.5
        )
        let checkIns = try [
            Self.checkIn(88.0, month: 11, day: 2, kind: .waist),
            Self.checkIn(86.5, month: 11, day: 20, kind: .waist),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts,
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            now: now,
            calendar: Self.calendar
        )
        let month = try #require(
            PersonalRecap.build(kind: .month, containing: now, input: input, bodyGoal: waistGoal)
        )
        #expect(month.pages.first { $0.id == "best-lift" }?.headline == "110 kg Squat.")
        let summary = try #require(month.pages.first { $0.id == "training-summary" })
        #expect(summary.headline == "3 workouts." && summary.bars.isEmpty)
        #expect(month.pages.first { $0.id == "body-change" }?.headline.contains("cm smaller.") == true)
    }

    @Test("AC-2/4: completed month steps comparison allows fewer and rest-day hydration pattern triggers")
    func completedStepsComparisonAndRestHydrationPattern() throws {
        let now = try Self.date(12, 5)
        let octSnaps = try (1 ... 6).map { day in
            try DailyHealthSnapshot(
                id: "2026-10-0\(day)", day: Self.date(10, day), steps: 9000, activeEnergyKcal: 400
            )
        }
        let novSnaps = try (1 ... 6).map { day in
            try DailyHealthSnapshot(
                id: "2026-11-0\(day)", day: Self.date(11, day), steps: 6000, activeEnergyKcal: 300
            )
        }
        let workouts = try [2, 4, 6].map { day in
            try WorkoutSession(
                startedAt: Self.date(11, day), durationMinutes: 40, sets: [Self.set("Row", kg: 60)]
            )
        }
        let waterLogs = try ([(2, 1200), (4, 1200), (6, 1200), (1, 2100), (3, 2100), (5, 2100)]).map {
            try WaterIntakeLog(
                amountMillilitres: $0.1, beverageKind: .water, loggedAt: Self.date(11, $0.0)
            )
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts,
            days: octSnaps + novSnaps,
            wellness: WellnessRoutineSnapshot(waterLogs: waterLogs),
            now: now,
            calendar: Self.calendar
        )
        let nov = try #require(
            PersonalRecap.build(kind: .month, containing: Self.date(11, 15), input: input)
        )
        let steps = try #require(nov.pages.first { $0.id == "movement-steps" })
        #expect(steps.detail.contains("fewer") && steps.bars.count == 2)
        let pattern = try #require(nov.pages.first { $0.id == "pattern-hydration" })
        #expect(pattern.headline == "You drink more on rest days." && pattern.isPattern)
    }

    @Test("AC-1: milestone recap prioritizes body goal and requires multiple days for then-and-now")
    func milestoneBodyGoalPriorityAndMultiDayLift() throws {
        let now = try Self.date(11, 20)
        let goal = try BodyGoal(
            measure: .weight, start: 85, startedOn: Self.date(11, 1), target: 80, pacePerWeek: 0.5
        )
        let sameDayWorkout = try WorkoutSession(
            startedAt: now,
            durationMinutes: 40,
            sets: [Self.set("Bench Press", kg: 60), Self.set("Bench Press", kg: 80)]
        )
        let input = try HistoricalAnalytics3DEngine.Input.fixture(
            workouts: [sameDayWorkout],
            measurements: MeasurementCheckInSnapshot(checkIns: [Self.checkIn(79.5, month: 11, day: 20)]),
            now: now,
            calendar: Self.calendar
        )
        let recap = try #require(
            PersonalRecap.build(kind: .milestone, containing: now, input: input, bodyGoal: goal)
        )
        #expect(recap.periodLabel == "80 kg")
        #expect(recap.pages.first?.detail.contains("Reached today.") == true)
        #expect(!recap.pages.contains { $0.id == "milestone-then-and-now" })
    }
}
