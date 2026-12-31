import BioCoachDomain
import Foundation
import Testing

// WHITEBOX: Public reports use fixed positive limits and cannot exercise the zero-limit fallback.
@testable import BioCoachAnalytics

@Suite("Historical 3D Analytics Boundary & Stability Regressions")
struct HistoricalAnalytics3DBoundaryTests {
    private static let fixedNow = Date(timeIntervalSince1970: 1_735_600_000)

    private static func utcCalendar() throws -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        return cal
    }

    @Test("The running training period starts today for the week range and this week for longer ones")
    func openTrainingPeriod() throws {
        let calendar = try Self.utcCalendar()
        let noon = try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 13, hour: 12)))
        func start(_ range: AnalyticsTimeRange) -> DateComponents {
            calendar.dateComponents(
                [.month, .day, .hour],
                from: HistoricalAnalytics3DEngine
                    .openTrainingPeriodStart(range: range, referenceDate: noon, calendar: calendar)
            )
        }
        #expect(start(.week) == DateComponents(month: 5, day: 13, hour: 0))
        // 13 May 2026 is a Wednesday, and this calendar's weeks start on Sunday.
        #expect(start(.month) == DateComponents(month: 5, day: 10, hour: 0))
    }

    @Test("AC-3 A protein-only entry shows its protein bar without a zero-calorie bar")
    func proteinOnlyNutritionBars() throws {
        let calendar = try Self.utcCalendar()
        let snapshot = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: Self.fixedNow, calendar: calendar),
            day: Self.fixedNow,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 0,
                proteinGrams: 40,
                carbsGrams: 0,
                fatGrams: 0,
                targetCaloriesKcal: 2000,
                targetProteinGrams: 160
            )
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [snapshot],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: Self.fixedNow,
            calendar: calendar
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .nutrition, range: .week, input: input)
        #expect(report.bars.map(\.rowLabel) == ["Protein"])
        #expect(report.bars.first?.normalizedHeight == 0.25)
    }

    @Test("AC-5 A zero sampling limit preserves every historical point in order")
    func zeroSamplingLimit() {
        let points = [6, 2, 6, 3]
        #expect(HistoricalAnalytics3DEngine.downsample(points, maxCount: 0) == points)
    }

    @Test("Future snapshots and future workouts past referenceDate are excluded from historical reports")
    func excludesFutureSnapshotsAboveReferenceDay() throws {
        let cal = try Self.utcCalendar()
        let today = Self.fixedNow
        let tomorrow = today.addingTimeInterval(86400 * 2)
        let snaps = [
            DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: today, calendar: cal),
                day: today,
                steps: 8000,
                activeEnergyKcal: 400,
                sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 23.0, hrvMilliseconds: 62)
            ),
            DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: tomorrow, calendar: cal),
                day: tomorrow,
                steps: 12000,
                activeEnergyKcal: 600,
                sleep: SleepRecord(durationHours: 9.0, bedtimeHour24: 22.0, hrvMilliseconds: 85)
            ),
        ]
        let todaySession = try Self.makeSession(date: today, name: "Bench Press", loadKg: 100, reps: 10)
        let futureSession = try Self.makeSession(date: tomorrow, name: "Deadlift", loadKg: 200, reps: 20)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [todaySession, futureSession],
            healthSnapshots: snaps,
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: today,
            calendar: cal
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .recovery, range: .week, input: input)
        #expect(report.kpis[0].value == "7.5 h")
        #expect(report.scatterPoints.count == 1)
        #expect(report.scatterPoints[0].axisZ == 1.0)
        #expect(report.scatterPoints.first?.detail.hasSuffix("1.0 t") == true)
    }

    private static func makeSession(
        date: Date,
        name: String,
        loadKg: Double,
        reps: Int
    ) throws -> WorkoutSession {
        try WorkoutSession(
            startedAt: date,
            durationMinutes: 45,
            sets: [ExerciseSetLog(
                exerciseName: name,
                loadKg: loadKg,
                reps: reps,
                rir: 1,
                mindMuscleConnection: 4,
                perceivedTension: 4
            )],
            isGymVisit: true
        )
    }

    @Test("Equal-timestamp weight readings produce identical EWMA regardless of input order")
    func equalTimestampEWMAIsOrderIndependent() throws {
        let checkInID = UUID()
        let lowID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let highID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let first = try BodyMeasurementReading(
            id: lowID,
            checkInID: checkInID,
            kind: .weight,
            value: 80,
            recordedAt: Self.fixedNow,
            source: .manualEntry
        )
        let second = try BodyMeasurementReading(
            id: highID,
            checkInID: checkInID,
            kind: .weight,
            value: 90,
            recordedAt: Self.fixedNow,
            source: .manualEntry
        )
        let forward = HistoricalAnalytics3DEngine.computeWeightTrend(readings: [first, second])
        let reversed = HistoricalAnalytics3DEngine.computeWeightTrend(readings: [second, first])
        #expect(forward.last?.trendWeightKg == reversed.last?.trendWeightKg)
    }

    @Test("Recovery cloud skips missing HRV days and Body report includes hip measurements")
    func recoverySkipsMissingHRVAndBodyIncludesHip() throws {
        let cal = try Self.utcCalendar()
        let noHRV = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: Self.fixedNow, calendar: cal),
            day: Self.fixedNow,
            steps: 7000,
            activeEnergyKcal: 300,
            sleep: SleepRecord(durationHours: 7.0, bedtimeHour24: 23.0)
        )
        let checkInID = UUID()
        let checkIn = try MeasurementCheckIn(
            id: checkInID,
            scheduledAt: Self.fixedNow,
            readings: [
                BodyMeasurementReading(
                    checkInID: checkInID,
                    kind: .hip,
                    value: 98.5,
                    recordedAt: Self.fixedNow,
                    source: .manualEntry
                ),
            ]
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [noHRV],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
            referenceDate: Self.fixedNow,
            calendar: cal
        )
        let recovery = HistoricalAnalytics3DEngine.buildReport(lens: .recovery, range: .week, input: input)
        #expect(recovery.scatterPoints.isEmpty)

        let body = HistoricalAnalytics3DEngine.buildReport(lens: .body, range: .week, input: input)
        #expect(body.rowLabels.contains("Hip"))
        #expect(body.bars.contains { $0.rowLabel == "Hip" && $0.detail.contains("98.5") })
    }

    @Test("Body report aligns Weight and Hip bars on a shared calendar-day timeline")
    func bodyReportAlignsMetricsOnSharedDayTimeline() throws {
        let cal = try Self.utcCalendar()
        let day1 = Self.fixedNow.addingTimeInterval(-86400 * 2)
        let day2 = Self.fixedNow.addingTimeInterval(-86400)
        let day3 = Self.fixedNow
        let checkIns = try [
            Self.makeCheckIn(date: day1, pairs: [(.weight, 80.0)]),
            Self.makeCheckIn(date: day2, pairs: [(.hip, 99.0)]),
            Self.makeCheckIn(date: day3, pairs: [(.weight, 79.5), (.hip, 98.5)]),
        ]
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            referenceDate: day3,
            calendar: cal
        )
        let body = HistoricalAnalytics3DEngine.buildReport(lens: .body, range: .week, input: input)
        #expect(body.columnLabels.count == 3)
        #expect(body.bars.filter { $0.rowLabel == "Scale Weight" }.map(\.columnIndex) == [0, 2])
        #expect(body.bars.filter { $0.rowLabel == "Hip" }.map(\.columnIndex) == [1, 2])
    }

    @Test("AC-3: BMI uses only height available by the weigh-in")
    func bodyMassIndexUsesHistoricallyKnownHeight() throws {
        let cal = try Self.utcCalendar()
        let first = Self.fixedNow.addingTimeInterval(-172_800)
        let later = Self.fixedNow.addingTimeInterval(-86400)
        let checkIns = try [
            Self.makeCheckIn(date: first, pairs: [(.weight, 80)]),
            Self.makeCheckIn(date: later, pairs: [(.height, 200)]),
            Self.makeCheckIn(
                date: Self.fixedNow,
                pairs: [(.weight, 80), (.estimatedMuscleMass, 33), (.biceps, 36)]
            ),
        ]
        let snapshot = MeasurementCheckInSnapshot(checkIns: checkIns)
        let bmi = HistoricalAnalytics3DEngine.bodyMassIndexTrend(measurements: snapshot, calendar: cal)
        #expect(bmi.map(\.date) == [Self.fixedNow])
        #expect(bmi.map(\.primaryValue) == [20])
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .body, range: .week, input: .init(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: .init(),
            measurements: snapshot,
            referenceDate: Self.fixedNow,
            calendar: cal
        ))
        #expect(report.bars.contains { $0.rowLabel == "Est. Muscle Mass" && $0.detail == "33.0 kg" })
        #expect(report.bars.contains { $0.rowLabel == "Biceps" && $0.detail == "36.0 cm" })
    }

    private static func makeCheckIn(
        date: Date,
        pairs: [(BodyMeasurementKind, Double)]
    ) throws -> MeasurementCheckIn {
        let checkInID = UUID()
        let readings = try pairs.map { kind, value in
            try BodyMeasurementReading(
                checkInID: checkInID,
                kind: kind,
                value: value,
                recordedAt: date,
                source: .manualEntry
            )
        }
        return MeasurementCheckIn(id: checkInID, scheduledAt: date, readings: readings)
    }
}

@Test("Nutrition window includes exact cutoff day and ignores zero-protein days in average")
func nutritionCutoffAndZeroProteinKPI() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let now = Date(timeIntervalSince1970: 1_735_600_000)
    let cutoff = try #require(AnalyticsTimeRange.week.cutoffDate(from: now, calendar: calendar))
    let cutoffDay = DailyHealthSnapshot(
        id: DailyHealthSnapshot.dayIdentifier(for: cutoff, calendar: calendar),
        day: cutoff,
        steps: 0,
        activeEnergyKcal: 0,
        nutrition: DailyNutrition(
            caloriesKcal: 100,
            proteinGrams: 0,
            carbsGrams: 25,
            fatGrams: 0,
            targetCaloriesKcal: 2000,
            targetProteinGrams: 160
        )
    )
    let today = DailyHealthSnapshot(
        id: DailyHealthSnapshot.dayIdentifier(for: now, calendar: calendar),
        day: now,
        steps: 0,
        activeEnergyKcal: 0,
        nutrition: DailyNutrition(
            caloriesKcal: 2000,
            proteinGrams: 160,
            carbsGrams: 200,
            fatGrams: 60,
            targetCaloriesKcal: 2000,
            targetProteinGrams: 160
        )
    )
    let input = HistoricalAnalytics3DEngine.Input(
        workouts: [],
        healthSnapshots: [cutoffDay, today],
        wellnessSnapshot: WellnessRoutineSnapshot(),
        measurements: MeasurementCheckInSnapshot(),
        referenceDate: now,
        calendar: calendar
    )
    let report = HistoricalAnalytics3DEngine.buildReport(lens: .nutrition, range: .week, input: input)
    #expect(report.trendSeries.count == 2)
    #expect(report.kpis.first(where: { $0.title == "Avg Protein" })?.value == "160 g")
    #expect(report.summaryInsight == "Tracked 0 hydration days and 2 total intake days in 7D.")
}

@Test("Exact start of tomorrow is excluded from historical analytics window and zero delta reads higher")
func excludesExactStartOfTomorrowAndFormatsZeroChange() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let now = Date(timeIntervalSince1970: 1_735_600_000)
    let startOfToday = calendar.startOfDay(for: now)
    let startOfTomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: startOfToday))
    let input = HistoricalAnalytics3DEngine.Input(
        workouts: [],
        healthSnapshots: [],
        wellnessSnapshot: WellnessRoutineSnapshot(),
        measurements: MeasurementCheckInSnapshot(),
        referenceDate: now,
        calendar: calendar
    )
    #expect(!HistoricalAnalytics3DEngine.isInWindow(startOfTomorrow, cutoff: nil, input: input))
    #expect(ObservedComparison.changeDescription(0.0) == "0.0 higher")
    #expect(HistoricalAnalytics3DEngine.downsample([0, 1, 2, 3, 4], maxCount: 3) == [0, 2, 4])
    let emptyTraining = HistoricalAnalytics3DEngine.buildReport(lens: .training, range: .week, input: input)
    #expect(emptyTraining.summaryInsight == "No working sets match this muscle and time range.")

    let checkInID = UUID()
    let checkIn = try MeasurementCheckIn(
        id: checkInID,
        scheduledAt: now,
        readings: [
            BodyMeasurementReading(
                checkInID: checkInID,
                kind: .bodyFatPercent,
                value: 15,
                recordedAt: now,
                source: .manualEntry
            ),
        ]
    )
    let bodyInput = HistoricalAnalytics3DEngine.Input(
        workouts: [],
        healthSnapshots: [],
        wellnessSnapshot: WellnessRoutineSnapshot(),
        measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
        referenceDate: now,
        calendar: calendar
    )
    let bodyReport = HistoricalAnalytics3DEngine.buildReport(lens: .body, range: .week, input: bodyInput)
    #expect(bodyReport.bars.contains { $0.rowIndex == 2 })
}
