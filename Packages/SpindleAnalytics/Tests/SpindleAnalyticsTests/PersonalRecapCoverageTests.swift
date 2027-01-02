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
                sets: [Self.set("Squat", kg: 200, isWarmup: true), Self.set("Squat", kg: 110)]
            ),
            WorkoutSession(
                startedAt: Self.date(11, 8),
                durationMinutes: 50,
                sets: [Self.set("Bench Press", kg: 110)]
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
        #expect(month.pages.first { $0.id == "best-lift" }?.headline == "110 kg Bench Press.")
        let summary = try #require(month.pages.first { $0.id == "training-summary" })
        #expect(summary.headline == "3 workouts." && summary.bars.isEmpty)
        #expect(month.pages.first { $0.id == "body-change" }?.headline.contains("cm smaller.") == true)
    }

    @Test("AC-2/4: completed month steps comparison uses daily average and rest-day hydration works")
    func completedStepsComparisonAndRestHydrationPattern() throws {
        let now = try Self.date(12, 5)
        let octSnaps = try (1 ... 10).map { day in
            try DailyHealthSnapshot(
                id: String(format: "2026-10-%02d", day),
                day: Self.date(10, day),
                steps: 9000,
                activeEnergyKcal: 400
            )
        }
        let novSnaps = try (1 ... 10).map { day in
            try DailyHealthSnapshot(
                id: String(format: "2026-11-%02d", day),
                day: Self.date(11, day),
                steps: 8500,
                activeEnergyKcal: 300
            )
        }
        let workouts = try [2, 4].map { day in
            try WorkoutSession(
                startedAt: Self.date(11, day), durationMinutes: 40, sets: [Self.set("Row", kg: 60)]
            )
        }
        let waterLogs = try ([(2, 1000), (4, 1000), (1, 2000), (3, 2000), (5, 2000), (6, 2000)]).map {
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
        #expect(steps.detail.contains("\(500.formatted()) fewer steps a day") && steps.bars.count == 2)
        #expect(abs(steps.bars[1].fill - (8500.0 / 9000.0)) < 0.001)
        let pattern = try #require(nov.pages.first { $0.id == "pattern-hydration" })
        #expect(pattern.headline == "You drink more on rest days." && pattern.isPattern)
        #expect(pattern.bars.first { $0.id == "water-train" }?.valueText == "\(1000.formatted()) mL")
        #expect(pattern.bars.first { $0.id == "water-rest" }?.valueText == "\(2000.formatted()) mL")
        #expect(abs((pattern.bars.first { $0.id == "water-train" }?.fill ?? 0) - 0.5) < 0.001)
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

    @Test("AC-1/2: PR picks largest gain, midnight boundary stays in month, week min is 2")
    func prGainRankingMidnightBoundaryAndWeekMinimum() throws {
        let monthStart = try #require(
            Self.calendar.date(from: DateComponents(year: 2026, month: 5, day: 1, hour: 0, minute: 0))
        )
        let now = try Self.date(5, 8)
        let workouts = try [
            WorkoutSession(
                startedAt: Self.date(4, 20),
                durationMinutes: 40,
                sets: [Self.set("Row", kg: 40), Self.set("Deadlift", kg: 120)]
            ),
            WorkoutSession(
                startedAt: monthStart,
                durationMinutes: 40,
                sets: [Self.set("Row", kg: 60), Self.set("Deadlift", kg: 125)]
            ),
            WorkoutSession(
                startedAt: Self.date(5, 3),
                durationMinutes: 40,
                sets: [Self.set("Row", kg: 70)]
            ),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, now: now, calendar: Self.calendar
        )
        let may = try #require(PersonalRecap.build(kind: .month, containing: now, input: input))
        let prPage = try #require(may.pages.first { $0.id == "best-lift-pr" })
        // Row gained +30 kg (40 -> 70) vs Deadlift +5 kg (120 -> 125); prior best is April's 40 kg, not May
        // 1's 60 kg
        #expect(prPage.headline == "70 kg Row." && prPage.detail.contains("previous best of 40 kg"))
        #expect(!may.pages.contains { $0.id == "training-summary" })
        let weekIn = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: Array(workouts.dropFirst()), now: now, calendar: Self.calendar
        )
        let week = try #require(PersonalRecap.build(kind: .week, containing: Self.date(5, 3), input: weekIn))
        #expect(week.pages.contains { $0.id == "training-summary" })
        let milestone = try #require(PersonalRecap.build(kind: .milestone, containing: now, input: input))
        let thenNow = milestone.pages.first { $0.id == "milestone-then-and-now" }
        #expect(thenNow?.headline == "Your first Row was 40 kg.")
    }

    @Test("AC-1: walk-only milestone at exact referenceDate sets startDate and singular extra count")
    func walkMilestoneAtExactReferenceDate() throws {
        let now = try Self.date(5, 8)
        let walk = try ConditioningSession(
            activity: "Walk", startedAt: now, durationSeconds: 5000, distanceMeters: 10000
        )
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            cardio: [walk], now: now, calendar: Self.calendar
        )
        let recap = try #require(PersonalRecap.build(kind: .milestone, containing: now, input: input))
        #expect(recap.startDate == now)
        #expect(recap.pages.first?.detail.contains("Plus 1 other earned milestone.") == true)
    }

    @Test("AC-2: unmeasured direct-log sessions never claim short durations; then-and-now ties sort by name")
    func unmeasuredDirectLogAndThenAndNowTie() throws {
        let now = try Self.date(7, 20)
        let sessions = try (1 ... 6).map { day in
            try WorkoutSession(
                startedAt: Self.date(7, day * 2),
                durationMinutes: 18,
                sets: [Self.set("Row", kg: day == 1 ? 20 : 30), Self.set("Curl", kg: day == 1 ? 20 : 30)],
                source: .manualEntry,
                recordedEndAt: nil
            )
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: sessions, now: now, calendar: Self.calendar
        )
        let month = try #require(PersonalRecap.build(kind: .month, containing: now, input: input))
        let summary = try #require(month.pages.first { $0.id == "training-summary" })
        #expect(summary.headline == "6 workouts." && summary.detail == "Logged across 6 sessions.")
        #expect(summary.bars.isEmpty)
        let milestone = try #require(PersonalRecap.build(kind: .milestone, containing: now, input: input))
        #expect(!milestone.pages.contains { $0.id == "milestone-short-sessions" })
        // Tied +10 kg gain and 30 kg best -> "Curl" wins alphabetically over "Row"
        #expect(milestone.pages.first { $0.id == "milestone-then-and-now" }?
            .headline == "Your first Curl was 20 kg.")
    }
}
