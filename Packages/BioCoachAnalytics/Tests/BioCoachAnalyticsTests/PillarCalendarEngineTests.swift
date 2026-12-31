import BioCoachDomain
import BioCoachTestSupport
import Foundation
import Testing

// WHITEBOX: Isolate the exact habit-count branch from the other calendar pillars.
@testable import BioCoachAnalytics

@Suite("PillarCalendarEngine")
struct PillarCalendarEngineTests {
    @Test("Exactly two completed habits meet the consistency goal")
    func twoHabitsMeetConsistencyGoal() {
        let detail = PillarCalendarEngine.evaluateConsistency(habits: [
            "hydration": true, "supplements": true, "training": false,
        ])
        #expect(detail.status == .met)
        #expect(detail.progress == 1)
    }

    private static func calendar(timeZoneID: String = "UTC") -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        return cal
    }

    private static func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 12,
        calendar: Calendar
    ) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        return calendar.date(from: comps) ?? Date(timeIntervalSince1970: 1_760_000_000)
    }

    private static func makeSnapshot(
        day: Date,
        steps: Int,
        sleepHours: Double,
        protein: (grams: Double, target: Double),
        withMood: Bool = true
    ) -> DailyHealthSnapshot {
        let cal = Self.calendar()
        return DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: cal),
            day: day,
            steps: steps,
            activeEnergyKcal: 400,
            sleep: SleepRecord(durationHours: sleepHours, bedtimeHour24: 22.5),
            nutrition: DailyNutrition(
                caloriesKcal: 2200,
                proteinGrams: protein.grams,
                carbsGrams: 210,
                fatGrams: 65,
                targetCaloriesKcal: 2300,
                targetProteinGrams: protein.target
            ),
            mood: withMood ? MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2) : nil
        )
    }

    @Test("Empty month produces exact calendar days with all pillars open")
    func emptyMonthProducesOpenDays() {
        let cal = Self.calendar()
        let ref = Self.date(2026, 2, 15, calendar: cal)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: ref,
            calendar: cal
        )
        let month = PillarCalendarEngine.month(containing: ref, input: input)
        #expect(month.days.count == 28)
        #expect(month.fullSweepDays == 0)
        #expect(month.pillarMetCounts[.physique] == 0)
        #expect(month.days.allSatisfy { $0.pillars.count == 5 })
        #expect(month.days[14].isToday)
        #expect(month.days[15].isFuture)
        #expect(month.days[15].pillars.allSatisfy { $0.status == .open })
    }

    @Test("Full day meets all 5 pillars and single-day gap gets zero-shame protection")
    func fullSweepAndGraceProtection() throws {
        let cal = Self.calendar()
        let day1 = Self.date(2026, 4, 1, calendar: cal)
        let day4 = Self.date(2026, 4, 4, calendar: cal)
        let set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let snap1 = Self.makeSnapshot(
            day: day1,
            steps: 9000,
            sleepHours: 7.5,
            protein: (165, 180)
        )
        let water = try WaterIntakeLog(amountMillilitres: 2000, loggedAt: day1, entryKind: .customAmount)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [WorkoutSession(startedAt: day1, durationMinutes: 40, sets: [set])],
            healthSnapshots: [snap1],
            wellnessSnapshot: WellnessRoutineSnapshot(waterLogs: [water]),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: day4,
            calendar: cal
        )
        let days = PillarCalendarEngine.range(from: day1, to: day4, input: input)
        #expect(days.count == 4)
        #expect(days[0].metCount == 5)
        #expect(days[0].overallStatus == .met)
        #expect(days[1].protectedCount == 5)
        #expect(days[1].overallStatus == .protected)
        #expect(days[2].openCount == 5)
        #expect(days[2].overallStatus == .open)
        #expect(days[3].isToday)
        #expect(days[3].openCount == 5)
    }

    @Test("DST spring-forward and fall-back months keep exact unique day counts")
    func dstMonthsHaveExactUniqueDays() {
        let nyCal = Self.calendar(timeZoneID: "America/New_York")
        let marchRef = Self.date(2026, 3, 20, calendar: nyCal)
        let marchInput = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: marchRef,
            calendar: nyCal
        )
        let march = PillarCalendarEngine.month(containing: marchRef, input: marchInput)
        #expect(march.days.count == 31)
        #expect(Set(march.days.map(\.id)).count == 31)

        let warsawCal = Self.calendar(timeZoneID: "Europe/Warsaw")
        let octRef = Self.date(2026, 10, 28, calendar: warsawCal)
        let octInput = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: octRef,
            calendar: warsawCal
        )
        let october = PillarCalendarEngine.month(containing: octRef, input: octInput)
        #expect(october.days.count == 31)
        #expect(Set(october.days.map(\.id)).count == 31)
    }

    @Test("Configurable thresholds change pillar status at exact boundaries")
    func thresholdBoundaryBehavior() throws {
        let cal = Self.calendar()
        let day = Self.date(2026, 5, 10, calendar: cal)
        let snap = Self.makeSnapshot(
            day: day,
            steps: 6000,
            sleepHours: 6.5,
            protein: (120, 150),
            withMood: false
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [snap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: day,
            calendar: cal
        )
        let strict = try PillarGoalThresholds(
            dailyStepGoal: 8000,
            sleepHoursGoal: 7.0,
            proteinTargetRatio: 0.85
        )
        let strictDay = PillarCalendarEngine.range(from: day, to: day, input: input, thresholds: strict)[0]
        #expect(strictDay.detail(for: .longevity)?.status == .partial)
        #expect(strictDay.detail(for: .physique)?.status == .partial)

        let relaxed = try PillarGoalThresholds(
            dailyStepGoal: 6000,
            sleepHoursGoal: 6.5,
            proteinTargetRatio: 0.80
        )
        let relaxedDay = PillarCalendarEngine.range(
            from: day,
            to: day,
            input: input,
            thresholds: relaxed
        )[0]
        #expect(relaxedDay.detail(for: .longevity)?.status == .met)
        #expect(relaxedDay.detail(for: .longevity)?.progress == 1)
        #expect(relaxedDay.detail(for: .physique)?.status == .met)
    }

    @Test("Property: calendar days always have 5 pillars, finite progress in 0...1, and open future days")
    func calendarInvariantsProperty() throws {
        let cal = Self.calendar()
        let ref = Self.date(2026, 6, 15, calendar: cal)
        try checkProperty(
            "PillarCalendarEngine invariants",
            trials: 60,
            seed: 128,
            generate: { rng in
                (0 ..< rng.nextInt(in: 0 ... 15)).map { idx in
                    let day = cal.date(byAdding: .day, value: -idx, to: ref) ?? ref
                    return Self.makeSnapshot(
                        day: day,
                        steps: rng.nextInt(in: 0 ... 15000),
                        sleepHours: rng.nextDouble(in: 3 ... 10),
                        protein: (rng.nextDouble(in: 0 ... 220), 170),
                        withMood: rng.nextBool()
                    )
                }
            },
            predicate: { snapshots in
                let input = HistoricalAnalytics3DEngine.Input(
                    workouts: [],
                    healthSnapshots: snapshots,
                    wellnessSnapshot: WellnessRoutineSnapshot(),
                    measurements: MeasurementCheckInSnapshot(),
                    referenceDate: ref,
                    calendar: cal
                )
                let month = PillarCalendarEngine.month(containing: ref, input: input)
                return month.days.count == 30 && month.days.allSatisfy { day in
                    day.pillars.count == 5
                        && day.pillars.allSatisfy {
                            $0.progress.isFinite && (0 ... 1).contains($0.progress)
                        }
                        && (!day.isFuture || day.pillars.allSatisfy { $0.status == .open })
                }
            }
        )
    }
}

extension PillarCalendarEngineTests {
    @Test("Midnight DST in America/Sao_Paulo Nov 2018 preserves 30 days and accurate today/future")
    func midnightDSTSaoPauloNov2018() {
        let spCal = Self.calendar(timeZoneID: "America/Sao_Paulo")
        let nov5 = Self.date(2018, 11, 5, hour: 12, calendar: spCal)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: nov5,
            calendar: spCal
        )
        let nov = PillarCalendarEngine.month(containing: nov5, input: input)
        #expect(nov.days.count == 30)
        #expect(Set(nov.days.map(\.id)).count == 30)
        let day5 = nov.days.first { $0.id == "2018-11-05" }
        #expect(day5?.isToday == true)
        #expect(day5?.isFuture == false)
    }

    @Test("Future workouts do not protect past strength days and steps-only goal matches evidence")
    func excludesFutureWorkoutsAndMatchesStepsGoal() throws {
        let cal = Self.calendar()
        let today = Self.date(2026, 5, 10, calendar: cal)
        let tomorrow = Self.date(2026, 5, 11, calendar: cal)
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let futureWorkouts = [0, 1, 2, 3].map { offset in
            WorkoutSession(
                startedAt: tomorrow.addingTimeInterval(Double(offset) * 3600),
                durationMinutes: 40,
                sets: [set]
            )
        }
        let snap = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: today, calendar: cal),
            day: today,
            steps: 8000,
            activeEnergyKcal: 400
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: futureWorkouts,
            healthSnapshots: [snap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: today,
            calendar: cal
        )
        let result = PillarCalendarEngine.range(from: today, to: today, input: input)[0]
        #expect(result.detail(for: .strength)?.status == .open)
        #expect(result.detail(for: .longevity)?.status == .met)
        #expect(result.detail(for: .longevity)?.goalSummary == "\(8000.formatted()) steps")
    }

    @Test("Zero-protein or zero-target nutrition falls back to body weigh-in partial credit")
    func zeroProteinFallsBackToBodyCheckIn() throws {
        let cal = Self.calendar()
        let today = Self.date(2026, 5, 10, calendar: cal)
        let checkInID = UUID()
        let checkIn = try MeasurementCheckIn(
            id: checkInID,
            scheduledAt: today,
            readings: [
                BodyMeasurementReading(
                    checkInID: checkInID,
                    kind: .weight,
                    value: 80,
                    recordedAt: today,
                    source: .manualEntry
                ),
            ]
        )
        let snap = Self.makeSnapshot(
            day: today,
            steps: 0,
            sleepHours: 6.0,
            protein: (0.0, 160.0),
            withMood: false
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [snap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
            referenceDate: today,
            calendar: cal
        )
        let day = PillarCalendarEngine.range(from: today, to: today, input: input)[0]
        #expect(day.detail(for: .physique)?.status == .partial)
    }
}
