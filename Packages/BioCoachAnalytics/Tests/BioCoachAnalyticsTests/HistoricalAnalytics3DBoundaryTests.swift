import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Historical 3D Analytics Boundary & Stability Regressions")
struct HistoricalAnalytics3DBoundaryTests {
    private static let fixedNow = Date(timeIntervalSince1970: 1_735_600_000)

    private static func utcCalendar() throws -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        return cal
    }

    @Test("Future snapshots past referenceDate are excluded from historical window reports")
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
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: snaps,
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: today,
            calendar: cal
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .recovery, range: .week, input: input)
        #expect(report.kpis[0].value == "7.5 h")
        #expect(report.scatterPoints.count == 1)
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
}
