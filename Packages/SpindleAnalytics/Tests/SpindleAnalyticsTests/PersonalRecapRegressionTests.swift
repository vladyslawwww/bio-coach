import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Personal recap accuracy regressions and mutation boundaries")
struct PersonalRecapRegressionTests {
    private static var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .gmt
        return cal
    }

    private static func date(
        year: Int = 2026,
        month: Int,
        day: Int,
        hour: Int = 12,
        minute: Int = 0,
        second: Int = 0
    ) throws -> Date {
        let comps = DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second
        )
        return try #require(calendar.date(from: comps))
    }

    private static func set(_ name: String, kg: Double, id: String? = nil) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            exerciseID: id,
            loadKg: kg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    @Test("AC-2: pillar percentages count only recorded days and treat automatic rest days honestly")
    func pillarPercentagesExcludeUnrecordedAndKeepAutoRestMisses() throws {
        let now = try Self.date(month: 9, day: 30)
        let snaps = try (1 ... 30).map { day -> DailyHealthSnapshot in
            let when = try Self.date(month: 9, day: day)
            let steps = day.isMultiple(of: 2) ? 1000 : 12000
            return DailyHealthSnapshot(
                id: String(format: "2026-09-%02d", day),
                day: when,
                steps: steps,
                activeEnergyKcal: 300,
                sleep: SleepRecord(durationHours: 8.0, bedtimeHour24: 22.5)
            )
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(days: snaps, now: now, calendar: Self.calendar)
        let year = try #require(PersonalRecap.build(kind: .year, containing: now, input: input))
        let page = try #require(year.pages.first { $0.id == "pillars" })
        // 30 recorded days out of 273 elapsed days -> denominator MUST be 30, not 273!
        #expect(page.headline == "Sleep led at 100%.")
        #expect(page.detail == "Sleep met on 30 of 30 days. Movement had the most room at 50%.")
        #expect(page.bars.first { $0.pillar == .movement }?.valueText == "50%")
        #expect(abs((page.bars.first { $0.pillar == .movement }?.fill ?? 0) - 0.5) < 0.001)
    }

    @Test("AC-2: prior-period step comparisons omit sparse coverage and compare daily averages")
    func priorPeriodCoverageGuards() throws {
        let now = try Self.date(year: 2026, month: 10, day: 28)
        let dec2025 = try (1 ... 5).map { day in
            try DailyHealthSnapshot(
                id: String(format: "2025-12-%02d", day),
                day: Self.date(year: 2025, month: 12, day: day),
                steps: 12000,
                activeEnergyKcal: 500
            )
        }
        let days2026 = try (1 ... 20).map { day in
            try DailyHealthSnapshot(
                id: String(format: "2026-10-%02d", day),
                day: Self.date(year: 2026, month: 10, day: day),
                steps: 4000,
                activeEnergyKcal: 250
            )
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            days: dec2025 + days2026, now: now, calendar: Self.calendar
        )
        let year = try #require(PersonalRecap.build(kind: .year, containing: now, input: input))
        let steps = try #require(year.pages.first { $0.id == "movement-steps" })
        #expect(steps.bars.isEmpty)
        #expect(!steps.detail.contains("previous year"))
    }

    @Test("AC-2: short sessions require measured durations, count per session, and need a majority")
    func shortSessionsDurationMajorityAndExactSessionCount() throws {
        let now = try Self.date(month: 7, day: 20)
        // 3 days with one Watch-timed 25-min session, one end-recorded 70-min MVS session, and one
        // unmeasured manualEntry direct-log session (18 min default, recordedEndAt: nil -> ignored!).
        let workouts = try [2, 6, 10].flatMap { day -> [WorkoutSession] in
            let morning = try Self.date(month: 7, day: day, hour: 9)
            let noon = try Self.date(month: 7, day: day, hour: 13)
            let evening = try Self.date(month: 7, day: day, hour: 18)
            let bench = try [Self.set("Bench Press", kg: 80)]
            let curl = try [Self.set("Curl", kg: 20)]
            let squat = try [Self.set("Squat", kg: 100)]
            return [
                WorkoutSession(startedAt: morning, durationMinutes: 25, sets: bench, source: .appleWatch),
                WorkoutSession(startedAt: noon, durationMinutes: 18, sets: curl, source: .manualEntry),
                WorkoutSession(
                    startedAt: evening,
                    durationMinutes: 70,
                    sets: squat,
                    isMinimumViableSession: true,
                    recordedEndAt: evening.addingTimeInterval(70 * 60)
                ),
            ]
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, now: now, calendar: Self.calendar
        )
        let month = try #require(PersonalRecap.build(kind: .month, containing: now, input: input))
        let summary = try #require(month.pages.first { $0.id == "training-summary" })
        #expect(summary.headline == "9 workouts.")
        #expect(summary.detail == "3 of 6 timed sessions took 25 minutes or less.")
        #expect(summary.bars.first { $0.id == "short-sessions" }?.label == "25 min or less")
        #expect(abs((summary.bars.first { $0.id == "short-sessions" }?.fill ?? 0) - 0.5) < 0.001)
        #expect(summary.bars.first { $0.id == "longer-sessions" }?.valueText == "3")
        // 3 of 6 timed is NOT a strict majority; unmeasured manualEntry sessions must NOT tip it!
        let milestone = try #require(PersonalRecap.build(kind: .milestone, containing: now, input: input))
        #expect(!milestone.pages.contains { $0.id == "milestone-short-sessions" })
    }

    @Test("AC-2: then-and-now compares first-day best to later-day best using canonical lift identity")
    func thenAndNowCanonicalIdentityAndNoFakeProgress() throws {
        let now = try Self.date(month: 8, day: 20)
        // Squat: day 1 has 60 and 100, day 2 only 70 -> no real progression (must be omitted!)
        // Bench Press: day 1 without ID (60), day 2 with flat_bb_bench (75) -> merged 60 -> 75!
        let workouts = try [
            WorkoutSession(
                startedAt: Self.date(month: 8, day: 1),
                durationMinutes: 40,
                sets: [
                    Self.set("Squat", kg: 60),
                    Self.set("Squat", kg: 100),
                    Self.set("Bench Press", kg: 60, id: nil),
                ]
            ),
            WorkoutSession(
                startedAt: Self.date(month: 8, day: 5),
                durationMinutes: 40,
                sets: [
                    Self.set("Squat", kg: 70),
                    Self.set("Bench Press", kg: 75, id: "flat_bb_bench"),
                ]
            ),
            WorkoutSession(
                startedAt: Self.date(month: 8, day: 8),
                durationMinutes: 40,
                sets: [Self.set("Row", kg: 60)]
            ),
            WorkoutSession(
                startedAt: Self.date(month: 8, day: 11),
                durationMinutes: 40,
                sets: [Self.set("Row", kg: 60)]
            ),
            WorkoutSession(
                startedAt: Self.date(month: 8, day: 14),
                durationMinutes: 40,
                sets: [Self.set("Row", kg: 60)]
            ),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, now: now, calendar: Self.calendar
        )
        let recap = try #require(PersonalRecap.build(kind: .milestone, containing: now, input: input))
        let page = try #require(recap.pages.first { $0.id == "milestone-then-and-now" })
        #expect(page.headline == "Your first Bench Press was 60 kg.")
        #expect(page.detail == "Now your best is 75 kg.")
        #expect(abs((page.bars.first { $0.id == "then" }?.fill ?? 0) - 0.8) < 0.001)
    }

    @Test("AC-4: correlation pattern merges Spindle-logged workouts into snapshots")
    func correlationPatternMergesSpindleWorkouts() throws {
        let now = try Self.date(month: 6, day: 12)
        // Days 1..8: odd days late bedtime (23.8) + Spindle workout NEXT day; even days early (22.0) + NO
        // workout next day.
        // Without merging input.workouts, all snapshots look workout-free -> zero pattern.
        // If reversed (early bedtimes followed by Spindle workouts, late bedtimes skipped), pattern MUST
        // trigger!
        let snaps = try (1 ... 9).map { day -> DailyHealthSnapshot in
            let bedtime = day.isMultiple(of: 2) ? 23.8 : 22.0
            return try DailyHealthSnapshot(
                id: String(format: "2026-06-%02d", day),
                day: Self.date(month: 6, day: day),
                steps: 6000,
                activeEnergyKcal: 300,
                sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: bedtime)
            )
        }
        // Train on days after early bedtimes (days 2, 4, 6, 8); skip after late bedtimes (days 3, 5, 7, 9).
        let workouts = try [2, 4, 6, 8].map { day in
            try WorkoutSession(
                startedAt: Self.date(month: 6, day: day),
                durationMinutes: 40,
                sets: [Self.set("Bench Press", kg: 80)]
            )
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, days: snaps, now: now, calendar: Self.calendar
        )
        let month = try #require(PersonalRecap.build(kind: .month, containing: now, input: input))
        let pattern = try #require(month.pages.first { $0.isPattern })
        #expect(pattern.id != "pattern-hydration")
        #expect(pattern.headline == "After late nights you train less often.")
        #expect(pattern.detail.contains("A pattern, not proof."))
    }

    @Test("AC-1/2: final-second walk, deterministic PR tie-breaking, and exact referenceDate")
    func finalSecondWalkAndDeterministicPRTieBreaking() throws {
        let marchEnd = try Self.date(month: 3, day: 31, hour: 23, minute: 59, second: 59)
            .addingTimeInterval(0.5)
        let walk = try ConditioningSession(
            activity: "Walk", startedAt: marchEnd, durationSeconds: 3000, distanceMeters: 5000
        )
        let prior = try WorkoutSession(
            startedAt: Self.date(month: 2, day: 10),
            durationMinutes: 30,
            sets: [Self.set("Squat", kg: 80), Self.set("Curl", kg: 20)]
        )
        let current = try WorkoutSession(
            startedAt: Self.date(month: 3, day: 31),
            durationMinutes: 30,
            sets: [Self.set("Squat", kg: 90), Self.set("Curl", kg: 30)]
        )
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: [prior, current],
            cardio: [walk],
            now: marchEnd,
            calendar: Self.calendar
        )
        let march = try #require(
            PersonalRecap.build(kind: .month, containing: Self.date(month: 3, day: 15), input: input)
        )
        #expect(march.pages.first { $0.id == "movement-distance" }?.headline == "5 km on foot.")
        #expect(march.pages.first { $0.id == "best-lift-pr" }?.headline == "90 kg Squat.")
    }

    @Test("AC-2: manual reading preference and 4-day week body change work accurately")
    func manualPreferenceAndWeekBodyChange() throws {
        let checkInID = UUID()
        let secondID = UUID()
        let mon = try Self.date(month: 3, day: 30)
        let fri = try Self.date(month: 4, day: 3)
        let healthReading = try BodyMeasurementReading(
            checkInID: checkInID, kind: .weight, value: 90.0, recordedAt: mon, source: .appleHealth
        )
        let manualMon = try BodyMeasurementReading(
            checkInID: checkInID, kind: .weight, value: 82.0, recordedAt: mon, source: .manualEntry
        )
        let manualFri = try BodyMeasurementReading(
            checkInID: secondID, kind: .weight, value: 83.5, recordedAt: fri, source: .manualEntry
        )
        let checkIns = [
            MeasurementCheckIn(id: checkInID, scheduledAt: mon, readings: [healthReading, manualMon]),
            MeasurementCheckIn(id: secondID, scheduledAt: fri, readings: [manualFri]),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            now: fri,
            calendar: Self.calendar
        )
        let week = try #require(PersonalRecap.build(kind: .week, containing: fri, input: input))
        let body = try #require(week.pages.first { $0.id == "body-change" })
        let expected = 1.5.formatted(.number.precision(.fractionLength(0 ... 1)))
        #expect(body.headline == "\(expected) kg heavier.")
    }
}
