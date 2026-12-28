import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Historical 3D Analytics Engine")
struct HistoricalAnalytics3DEngineTests {
    private static let fixedNow = Date(timeIntervalSince1970: 1_735_600_000)

    private static func utcCalendar() throws -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        return cal
    }

    private static func makeSet(
        _ name: String,
        _ kg: Double,
        _ reps: Int,
        _ rir: Int
    ) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: kg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    @Test("Training 3D report aggregates muscle x week bars, scatter cloud, and KPIs")
    func trainingReportAggregatesMusclesAndWeeks() throws {
        let cal = try Self.utcCalendar()
        let workouts = try [
            WorkoutSession(
                startedAt: Self.fixedNow.addingTimeInterval(-10 * 86400),
                durationMinutes: 50,
                sets: [
                    Self.makeSet("Bench Press", 80, 8, 1),
                    Self.makeSet("Bench Press", 80, 8, 0),
                    Self.makeSet("Barbell Row", 70, 10, 1),
                ],
                isGymVisit: true
            ),
            WorkoutSession(
                startedAt: Self.fixedNow.addingTimeInterval(-2 * 86400),
                durationMinutes: 55,
                sets: [
                    Self.makeSet("Bench Press", 85, 8, 0),
                    Self.makeSet("Squat", 110, 5, 1),
                ],
                isGymVisit: true
            ),
        ]
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: workouts,
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: Self.fixedNow,
            calendar: cal
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .training, range: .month, input: input)
        #expect(!report.isEmpty)
        #expect(report.bars.count >= 3)
        #expect(report.scatterPoints.count == 5)
        #expect(report.kpis.first?.value == "5")
        #expect(report.rowLabels.contains("Chest"))
    }

    @Test("Training bar detail reports average RIR for its working sets")
    func trainingBarReportsAverageRIR() throws {
        let cal = try Self.utcCalendar()
        let workout = try WorkoutSession(
            startedAt: Self.fixedNow,
            durationMinutes: 45,
            sets: [
                Self.makeSet("Bench Press", 60, 10, 1),
                Self.makeSet("Bench Press", 60, 10, 3),
            ],
            isGymVisit: true
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [workout],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: Self.fixedNow,
            calendar: cal
        )

        let report = HistoricalAnalytics3DEngine.buildReport(lens: .training, range: .month, input: input)
        let bar = try #require(report.bars.first)

        #expect(bar.detail.contains("avg RIR 2.0"))
    }

    @Test("Recovery and Nutrition 3D reports surface sleep, HRV, effective hydration, caffeine, and stack")
    func recoveryAndNutritionReports() throws {
        let cal = try Self.utcCalendar()
        let day1 = Self.fixedNow.addingTimeInterval(-2 * 86400)
        let day2 = Self.fixedNow.addingTimeInterval(-86400)
        let snaps = [
            Self.makeHealthDay(day1, steps: 9400, sleep: 7.8, hrv: 68, cal: cal),
            Self.makeHealthDay(day2, steps: 11200, sleep: 8.2, hrv: 74, cal: cal),
        ]
        let input = try HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: snaps,
            wellnessSnapshot: Self.makeWellnessFixture(day: day1),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: Self.fixedNow,
            calendar: cal
        )
        let recovery = HistoricalAnalytics3DEngine.buildReport(lens: .recovery, range: .week, input: input)
        #expect(recovery.bars.count == 10)
        #expect(recovery.kpis[0].value == "8.0 h")
        #expect(recovery.summaryInsight.contains("8.0 h"))

        let emptyInput = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: Self.fixedNow,
            calendar: cal
        )
        let emptyRecovery = HistoricalAnalytics3DEngine.buildReport(
            lens: .recovery,
            range: .week,
            input: emptyInput
        )
        #expect(emptyRecovery.isEmpty)
        #expect(emptyRecovery.summaryInsight.contains("Sync Apple Health"))

        let nutrition = HistoricalAnalytics3DEngine.buildReport(lens: .nutrition, range: .week, input: input)
        #expect(nutrition.kpis.map(\.value) == ["550 mL", "170 g", "100%"])
        #expect(nutrition.bars.contains { $0.rowLabel == "Hydration" && $0.detail.contains("550") })
        #expect(nutrition.bars.contains { $0.detail == "130 / 400 mg" && $0.normalizedHeight == 0.325 })

        let record = try ExerciseSessionRecord(
            sessionID: UUID(),
            date: Self.fixedNow,
            sets: [Self.makeSet("Bench Press", 80, 8, 1), Self.makeSet("Bench Press", 80, 6, 0)]
        )
        #expect(record.totalReps == 14)
    }

    private static func makeWellnessFixture(day: Date) throws -> WellnessRoutineSnapshot {
        let creatine = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        return try WellnessRoutineSnapshot(
            waterRoutine: WaterRoutine(bottleAmountMillilitres: 750, dailyBottleGoal: 2),
            supplementStack: [creatine],
            waterLogs: [
                WaterIntakeLog(
                    amountMillilitres: 500,
                    beverageKind: .electrolytes,
                    loggedAt: day,
                    entryKind: .customAmount
                ),
            ],
            supplementLogs: [day, day.addingTimeInterval(86400)].map { loggedAt in
                try SupplementIntakeLog(
                    scheduleID: creatine.id,
                    scheduleName: "Creatine",
                    amount: "5",
                    unit: "g",
                    loggedAt: loggedAt
                )
            },
            caffeineLogs: [CaffeineIntakeLog(milligrams: 130, source: .doubleEspresso, loggedAt: day)]
        )
    }

    @Test("Body report computes EWMA smoothed trend weight and weekly rate alongside body fat and waist")
    func bodyReportEWMAAndComposition() throws {
        let cal = try Self.utcCalendar()
        let checkIns = try [
            Self.makeCheckIn(daysAgo: 14, weight: 82.0, bodyFat: 16.5, waist: nil),
            Self.makeCheckIn(daysAgo: 7, weight: 81.2, bodyFat: nil, waist: nil),
            Self.makeCheckIn(daysAgo: 0, weight: 80.6, bodyFat: nil, waist: 83.5),
        ]
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            referenceDate: Self.fixedNow,
            calendar: cal
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .body, range: .month, input: input)
        let lastPoint = try #require(report.trendSeries.last)
        #expect(lastPoint.primaryValue == 80.6)
        let smoothed = try #require(lastPoint.secondaryValue)
        #expect(smoothed > 80.6 && smoothed < 82.0)
        #expect(report.kpis[2].title == "Body Fat")
        #expect(report.kpis[2].value == "16.5%")
    }

    private static func makeHealthDay(
        _ date: Date,
        steps: Int,
        sleep: Double,
        hrv: Double,
        cal: Calendar
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: date, calendar: cal),
            day: date,
            steps: steps,
            activeEnergyKcal: 550,
            sleep: SleepRecord(durationHours: sleep, bedtimeHour24: 23.0, hrvMilliseconds: hrv),
            nutrition: DailyNutrition(
                caloriesKcal: 2400,
                proteinGrams: 170,
                carbsGrams: 240,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160
            ),
            mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
            heart: HeartMetrics(restingHeartRateBpm: 54, hrvMilliseconds: hrv)
        )
    }

    private static func makeCheckIn(
        daysAgo: Int,
        weight: Double,
        bodyFat: Double?,
        waist: Double?
    ) throws -> MeasurementCheckIn {
        let id = UUID()
        let date = fixedNow.addingTimeInterval(Double(-daysAgo) * 86400)
        var readings = try [
            BodyMeasurementReading(
                checkInID: id,
                kind: .weight,
                value: weight,
                recordedAt: date,
                source: .manualEntry
            ),
        ]
        if let bodyFat {
            try readings.append(BodyMeasurementReading(
                checkInID: id,
                kind: .bodyFatPercent,
                value: bodyFat,
                recordedAt: date,
                source: .manualEntry
            ))
        }
        if let waist {
            try readings.append(BodyMeasurementReading(
                checkInID: id,
                kind: .waist,
                value: waist,
                recordedAt: date,
                source: .manualEntry
            ))
        }
        return MeasurementCheckIn(id: id, scheduledAt: date, readings: readings)
    }
}
