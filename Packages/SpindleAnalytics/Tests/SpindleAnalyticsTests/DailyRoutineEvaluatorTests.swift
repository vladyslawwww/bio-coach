import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("DailyRoutineEvaluator")
struct DailyRoutineEvaluatorTests {
    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    private static func morningWellness(at morning: Date) throws -> WellnessRoutineSnapshot {
        let supp = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        let suppLog = try SupplementIntakeLog(
            scheduleID: supp.id,
            scheduleName: supp.name,
            amount: supp.amount,
            unit: supp.unit,
            loggedAt: morning
        )
        let caffeine = try CaffeineIntakeLog(milligrams: 120, source: .espresso, loggedAt: morning)
        let water = try WaterIntakeLog(amountMillilitres: 2500, loggedAt: morning)
        return WellnessRoutineSnapshot(
            waterLogs: [water],
            supplements: [supp],
            supplementLogs: [suppLog],
            caffeineLogs: [caffeine]
        )
    }

    private static func fullMorningInput(
        at morning: Date,
        cal: Calendar
    ) throws -> HistoricalAnalytics3DEngine.Input {
        let dayID = DailyHealthSnapshot.dayIdentifier(for: morning, calendar: cal)
        let checkInID = UUID()
        let weightCheckIn = try MeasurementCheckIn(
            id: checkInID,
            scheduledAt: morning,
            readings: [
                BodyMeasurementReading(
                    checkInID: checkInID,
                    kind: .weight,
                    value: 81.2,
                    recordedAt: morning,
                    source: .manualEntry
                ),
            ]
        )
        let set = try ExerciseSetLog(
            exerciseName: "Pull-Up",
            loadKg: 0,
            reps: 10,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let snap = DailyHealthSnapshot(
            id: dayID,
            day: morning,
            steps: 5000,
            activeEnergyKcal: 250,
            mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2)
        )
        return try HistoricalAnalytics3DEngine.Input.fixture(
            workouts: [WorkoutSession(startedAt: morning, durationMinutes: 30, sets: [set])],
            days: [snap],
            wellness: Self.morningWellness(at: morning),
            measurements: MeasurementCheckInSnapshot(checkIns: [weightCheckIn]),
            now: morning,
            calendar: cal
        )
    }

    @Test("Auto-detects completed items from logged weigh-in, mood, caffeine, water, stack, and workout")
    func autoCompletionFromLoggedData() throws {
        let cal = Self.utcCalendar
        let morning = Date(timeIntervalSince1970: 1_775_030_400) // 2026-04-01 08:00 UTC
        let input = try Self.fullMorningInput(at: morning, cal: cal)

        let eval = DailyRoutineEvaluator.evaluate(archive: .empty, input: input)
        #expect(eval.activeSlot == .morning)
        let byKind = Dictionary(uniqueKeysWithValues: eval.items.map { ($0.item.kind, $0.status) })
        #expect(byKind[.weighIn] == .completedAuto)
        #expect(byKind[.moodEnergyCheckIn] == .completedAuto)
        #expect(byKind[.morningSupplements] == .completedAuto)
        #expect(byKind[.caffeineLog] == .completedAuto)
        #expect(byKind[.hydrationTarget] == .completedAuto)
        #expect(byKind[.workoutOrMVS] == .completedAuto)
        #expect(byKind[.bodyMeasurements] == .due)
        #expect(byKind[.eveningCloseout] == .due)
    }

    @Test("Biweekly body measurements stay notDueYet until cadence elapses and support manual skip")
    func biweeklyCadenceAndManualSkip() throws {
        let cal = Self.utcCalendar
        let loggedDate = Date(timeIntervalSince1970: 1_775_030_400)
        let day13 = cal.date(byAdding: .day, value: 13, to: loggedDate) ?? loggedDate
        let day14 = cal.date(byAdding: .day, value: 14, to: loggedDate) ?? loggedDate
        let tapeID = UUID()
        let tapeCheckIn = try MeasurementCheckIn(
            id: tapeID,
            scheduledAt: loggedDate,
            readings: [
                BodyMeasurementReading(
                    checkInID: tapeID,
                    kind: .waist,
                    value: 82.0,
                    recordedAt: loggedDate,
                    source: .manualEntry
                ),
            ]
        )
        let measurements = MeasurementCheckInSnapshot(checkIns: [tapeCheckIn])

        func evalStatus(on date: Date, archive: DailyRoutineArchive = .empty) -> RoutineItemStatus? {
            let input = HistoricalAnalytics3DEngine.Input.fixture(
                measurements: measurements,
                now: date,
                calendar: cal
            )
            return DailyRoutineEvaluator.evaluate(archive: archive, input: input)
                .items.first { $0.item.kind == .bodyMeasurements }?.status
        }

        #expect(evalStatus(on: day13) == .notDueYet(daysUntilDue: 1))
        #expect(evalStatus(on: day14) == .due)

        let day14ID = DailyHealthSnapshot.dayIdentifier(for: day14, calendar: cal)
        let skippedArchive = DailyRoutineArchive(
            config: .standard,
            dayOverrides: [
                day14ID: RoutineDayOverride(
                    dayID: day14ID,
                    skippedItemIDs: [RoutineItemKind.bodyMeasurements.rawValue]
                ),
            ]
        )
        #expect(evalStatus(on: day14, archive: skippedArchive) == .skipped)
    }

    @Test("A weekly weigh-in waits after a weight, not after a tape measurement", arguments: [
        (BodyMeasurementKind.weight, RoutineItemStatus.notDueYet(daysUntilDue: 4)), (.waist, .due),
    ])
    func weeklyWeighIn(kind: BodyMeasurementKind, expected: RoutineItemStatus) throws {
        let now = Date(timeIntervalSince1970: 1_775_030_400)
        let logged = now.addingTimeInterval(-3 * 86400)
        let id = UUID()
        let reading = try BodyMeasurementReading(
            checkInID: id, kind: kind, value: 82, recordedAt: logged, source: .manualEntry
        )
        let checkIn = MeasurementCheckIn(id: id, scheduledAt: logged, readings: [reading])
        let weekly = try DailyRoutineConfig.standard
            .updatingItem(id: RoutineItemKind.weighIn.rawValue, cadenceDays: 7)
        let evaluation = DailyRoutineEvaluator.evaluate(
            archive: DailyRoutineArchive(config: weekly),
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
                now: now,
                calendar: Self.utcCalendar
            )
        )
        #expect(evaluation.items.first { $0.item.kind == .weighIn }?.status == expected)
    }

    @Test("Midnight DST cadence in Sao Paulo turns due after exact 14 days")
    func midnightDSTCadenceSaoPaulo() throws {
        var spCal = Calendar(identifier: .gregorian)
        spCal.timeZone = TimeZone(identifier: "America/Sao_Paulo") ?? .current
        let nov4 = try #require(spCal.date(from: DateComponents(year: 2018, month: 11, day: 4, hour: 12)))
        let nov18 = try #require(spCal.date(from: DateComponents(year: 2018, month: 11, day: 18, hour: 12)))
        let tapeID = UUID()
        let checkIn = try MeasurementCheckIn(
            id: tapeID,
            scheduledAt: nov4,
            readings: [
                BodyMeasurementReading(
                    checkInID: tapeID,
                    kind: .waist,
                    value: 81,
                    recordedAt: nov4,
                    source: .manualEntry
                ),
            ]
        )
        let evalNov18 = DailyRoutineEvaluator.evaluate(
            archive: .empty,
            input: HistoricalAnalytics3DEngine.Input.fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
                now: nov18,
                calendar: spCal
            )
        )
        #expect(evalNov18.items.first { $0.item.kind == .bodyMeasurements }?.status == .due)
    }

    @Test("Manual check-off restarts multi-day cadence for any routine item")
    func manualCompletionCadenceForCustomItem() throws {
        let customConfig = try DailyRoutineConfig.standard.updatingItem(
            id: RoutineItemKind.eveningCloseout.rawValue,
            cadenceDays: 7
        )
        let manualArchive = DailyRoutineArchive(
            config: customConfig,
            dayOverrides: [
                "2026-04-01": RoutineDayOverride(
                    dayID: "2026-04-01",
                    completedItemIDs: [RoutineItemKind.eveningCloseout.rawValue]
                ),
            ]
        )
        let nextDay = Date(timeIntervalSince1970: 1_775_131_200) // 2026-04-02 12:00 UTC
        let evalManual = DailyRoutineEvaluator.evaluate(
            archive: manualArchive,
            input: HistoricalAnalytics3DEngine.Input.fixture(
                now: nextDay,
                calendar: Self.utcCalendar
            )
        )
        let status = evalManual.items.first { $0.item.kind == .eveningCloseout }?.status
        #expect(status == .notDueYet(daysUntilDue: 6))
    }

    @Test("Auto-completed caffeine honors multi-day cadence and same-day future workout stays due")
    func autoCompletionCadenceForCaffeineAndSameDayFutureWorkout() throws {
        let cal = Self.utcCalendar
        let day1 = Date(timeIntervalSince1970: 1_775_030_400) // 2026-04-01 08:00 UTC
        let day2Morning = Date(timeIntervalSince1970: 1_775_116_800) // 2026-04-02 08:00 UTC
        let day2Evening = Date(timeIntervalSince1970: 1_775_152_800) // 2026-04-02 18:00 UTC
        let config = try DailyRoutineConfig.standard.updatingItem(
            id: RoutineItemKind.caffeineLog.rawValue,
            cadenceDays: 7
        )
        let caffeine = try CaffeineIntakeLog(milligrams: 120, source: .espresso, loggedAt: day1)
        let set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: [WorkoutSession(startedAt: day2Evening, durationMinutes: 40, sets: [set])],
            wellness: WellnessRoutineSnapshot(caffeineLogs: [caffeine]),
            now: day2Morning,
            calendar: cal
        )
        let eval = DailyRoutineEvaluator.evaluate(
            archive: DailyRoutineArchive(config: config),
            input: input
        )
        let byKind = Dictionary(uniqueKeysWithValues: eval.items.map { ($0.item.kind, $0.status) })
        #expect(byKind[.caffeineLog] == .notDueYet(daysUntilDue: 6))
        #expect(byKind[.workoutOrMVS] == .due)
    }
}
