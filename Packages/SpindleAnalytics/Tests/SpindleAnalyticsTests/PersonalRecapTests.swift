import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Personal recaps for calendar periods and milestones")
struct PersonalRecapTests {
    private static var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .gmt
        return cal
    }

    private static func date(year: Int, month: Int, day: Int, hour: Int = 12) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    private static func set(_ name: String, kg: Double) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: kg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    private static func snapshot(
        day: Date,
        steps: Int,
        sleepHours: Double? = 7.6,
        bedtime: Double = 22.8,
        mood: Int = 4,
        workouts: [WorkoutSession] = []
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
            day: day,
            steps: steps,
            activeEnergyKcal: 420,
            sleep: sleepHours.map { SleepRecord(durationHours: $0, bedtimeHour24: bedtime) },
            nutrition: DailyNutrition(
                caloriesKcal: 2300,
                proteinGrams: 170,
                carbsGrams: 240,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuViaHealthKit
            ),
            mood: MoodCheckIn(moodScore: mood, energyScore: 4, stressScore: 2),
            workouts: workouts
        )
    }

    @Test("AC-1: builds calendar week, month, quarter, year, and milestone recaps with exact boundaries")
    func calendarBoundariesAndFutureExclusions() throws {
        // Reference date: Thursday 2026-04-09 12:00 UTC (Week: Apr 6..12, Month: Apr, Q2: Apr..Jun, Year:
        // 2026)
        let now = try Self.date(year: 2026, month: 4, day: 9)
        let priorMarch = try Self.date(year: 2026, month: 3, day: 25)
        let weekDay1 = try Self.date(year: 2026, month: 4, day: 6)
        let weekDay2 = try Self.date(year: 2026, month: 4, day: 8)
        let futureDay = try Self.date(year: 2026, month: 4, day: 11)

        let workouts = try [
            WorkoutSession(
                startedAt: priorMarch,
                durationMinutes: 40,
                sets: [Self.set("Bench Press", kg: 80)]
            ),
            WorkoutSession(startedAt: weekDay1, durationMinutes: 20, sets: [Self.set("Bench Press", kg: 85)]),
            WorkoutSession(startedAt: weekDay2, durationMinutes: 22, sets: [Self.set("Bench Press", kg: 90)]),
            WorkoutSession(
                startedAt: futureDay,
                durationMinutes: 40,
                sets: [Self.set("Bench Press", kg: 140)]
            ),
        ]
        let snaps = [
            Self.snapshot(day: priorMarch, steps: 9000),
            Self.snapshot(day: weekDay1, steps: 8000),
            Self.snapshot(day: weekDay2, steps: 9000),
            Self.snapshot(day: futureDay, steps: 50000),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, days: snaps, now: now, calendar: Self.calendar
        )

        let week = try #require(PersonalRecap.build(kind: .week, containing: now, input: input))
        #expect(DailyHealthSnapshot
            .dayIdentifier(for: week.startDate, calendar: Self.calendar) == "2026-04-06")
        #expect(week.endDate == now)
        let prPage = try #require(week.pages.first { $0.id == "best-lift-pr" })
        // Must report 90 kg (vs 80 kg in March), NEVER the future 140 kg lift
        #expect(prPage.headline.contains("90") && !prPage.headline.contains("140"))
        // Future 50,000 steps must be excluded
        let stepsPage = try #require(week.pages.first { $0.id == "movement-steps" })
        #expect(stepsPage.headline == "\(17000.formatted()) steps.")

        let quarter = try #require(PersonalRecap.build(kind: .quarter, containing: now, input: input))
        #expect(DailyHealthSnapshot
            .dayIdentifier(for: quarter.startDate, calendar: Self.calendar) == "2026-04-01")
        let year = try #require(PersonalRecap.build(kind: .year, containing: now, input: input))
        #expect(DailyHealthSnapshot
            .dayIdentifier(for: year.startDate, calendar: Self.calendar) == "2026-01-01")
        let milestone = try #require(PersonalRecap.build(kind: .milestone, containing: now, input: input))
        #expect(!milestone.pages.isEmpty)
        #expect(milestone.pages.contains { $0.id == "milestone-then-and-now" })
    }

    @Test("AC-2: omits empty recaps, empty pages, and unsupported prior-period comparisons; no fixed length")
    func omitsUnsupportedComparisonsAndEmptyRecaps() throws {
        let now = try Self.date(year: 2026, month: 5, day: 14)
        let empty = HistoricalAnalytics3DEngine.Input.fixture(now: now, calendar: Self.calendar)
        #expect(PersonalRecap.available(input: empty).isEmpty)

        // Only 2 days of steps in May (no April data -> comparison must be omitted, only 1 page emitted!)
        let may10 = try Self.date(year: 2026, month: 5, day: 10)
        let may12 = try Self.date(year: 2026, month: 5, day: 12)
        let snaps = [
            DailyHealthSnapshot(id: "2026-05-10", day: may10, steps: 6000, activeEnergyKcal: 300),
            DailyHealthSnapshot(id: "2026-05-12", day: may12, steps: 7000, activeEnergyKcal: 350),
        ]
        let sparse = HistoricalAnalytics3DEngine.Input.fixture(days: snaps, now: now, calendar: Self.calendar)
        let month = try #require(PersonalRecap.build(kind: .month, containing: now, input: sparse))
        #expect(month.pages.count == 1)
        let stepsPage = try #require(month.pages.first)
        #expect(stepsPage.id == "movement-steps")
        #expect(stepsPage.bars.isEmpty)
        #expect(!stepsPage.detail.contains("previous"))
    }

    @Test("AC-1/2: available falls back to previous completed period when current period is empty")
    func availableFallsBackToPreviousCompletedPeriod() throws {
        // Jan 1, 2027 with logs only in December 2026
        let jan1 = try Self.date(year: 2027, month: 1, day: 1)
        let snaps = try (10 ... 20).map { day in
            let dayDate = try Self.date(year: 2026, month: 12, day: day)
            return Self.snapshot(day: dayDate, steps: 8000)
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(days: snaps, now: jan1, calendar: Self.calendar)
        let recaps = PersonalRecap.available(input: input)
        let month = try #require(recaps.first { $0.kind == .month })
        #expect(DailyHealthSnapshot
            .dayIdentifier(for: month.startDate, calendar: Self.calendar) == "2026-12-01")
        let year = try #require(recaps.first { $0.kind == .year })
        #expect(DailyHealthSnapshot
            .dayIdentifier(for: year.startDate, calendar: Self.calendar) == "2026-01-01")
    }

    @Test("AC-4: pattern pages reuse correlation/hydration data and distinguish patterns from causes")
    func patternsDistinguishedFromCauses() throws {
        let now = try Self.date(year: 2026, month: 6, day: 20)
        let work = try Self.set("Squat", kg: 90)
        let trainOffsets = [2, 4, 6, 8]
        let restOffsets = [1, 3, 5, 7]
        let workouts = try trainOffsets.map { day in
            try WorkoutSession(
                startedAt: Self.date(year: 2026, month: 6, day: day),
                durationMinutes: 40,
                sets: [work]
            )
        }
        let waterLogs = try (trainOffsets.map { ($0, 2200) } + restOffsets.map { ($0, 1000) })
            .map { day, ml in
                try WaterIntakeLog(
                    amountMillilitres: ml,
                    beverageKind: .water,
                    loggedAt: Self.date(year: 2026, month: 6, day: day)
                )
            }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts,
            wellness: WellnessRoutineSnapshot(waterLogs: waterLogs),
            now: now,
            calendar: Self.calendar
        )
        let month = try #require(PersonalRecap.build(kind: .month, containing: now, input: input))
        let pattern = try #require(month.pages.first { $0.isPattern })
        #expect(pattern.detail.contains("A pattern, not proof."))
        #expect(pattern.facts.contains { $0.contains("not proof of cause") })
        #expect(pattern.bars.count == 2)
    }
}
