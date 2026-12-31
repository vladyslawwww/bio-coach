import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Body weight reviews")
struct BodyWeightReviewTests {
    private static let reference = Date(timeIntervalSince1970: 1_767_225_600)

    @Test("Daily averages prefer a manual weigh-in and expenditure requires dense overlapping records")
    func bodyWeightReviewUsesDailyCoverage() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let dates = try (1 ... 28).map { offset in
            try #require(calendar.date(byAdding: .day, value: -offset, to: Self.reference))
        }
        let checkIns = try dates.flatMap { date in
            try [
                checkIn(weight: 80, source: .manualEntry, date: date),
                checkIn(weight: 95, source: .appleHealth, date: date.addingTimeInterval(600)),
            ]
        }
        let full = review(checkIns, days: dates, calendar: calendar)
        #expect(full.weeks.reduce(0) { $0 + $1.weighInDays } == 28)
        #expect(full.weeks.allSatisfy { $0.averageWeightKg == 80 })
        #expect(full.estimatedExpenditureKcal == 2300)
        #expect(full.weeks.last?.averageCarbohydratesGrams == nil)
        #expect(full.weeks.last?.averageProteinGrams == 110)
        let estimate = try #require(full.expenditure)
        #expect(estimate.approximate95PercentIntervalKcal == 2300 ... 2300)
        #expect(estimate.intakeDays == 28)
        #expect(estimate.weighInDays == 28)
        let atWindowStart = try #require(calendar.date(byAdding: .day, value: -28, to: Self.reference))
        let outsideBeforeStart = try #require(calendar.date(byAdding: .day, value: -29, to: Self.reference))
        #expect(atWindowStart < Self.reference)
        #expect(outsideBeforeStart < atWindowStart)

        let sparse = review(checkIns, days: Array(dates.prefix(20)), calendar: calendar)
        #expect(sparse.estimatedExpenditureKcal == nil)
    }

    @Test("Tape estimates stay in their chosen formula and reject invalid circumferences")
    func tapeMeasurements() throws {
        let tape: [BodyMeasurementKind: Double] = [.height: 175, .waist: 86, .neck: 38]
        let result = try #require(CircumferenceBodyFat.estimate(method: .navyMen, measurements: tape))
        #expect(abs(result - 17.8) < 0.1)
        #expect(CircumferenceBodyFat.estimate(method: .navyWomen, measurements: tape) == nil)
        #expect(CircumferenceBodyFat.estimate(
            method: .navyMen,
            measurements: [.height: 175, .waist: 32, .neck: 38]
        ) == nil)
    }

    @Test("Expenditure includes exactly 28 days and ignores the prior day")
    func expenditureBoundary() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let atStart = try #require(calendar.date(byAdding: .day, value: -28, to: Self.reference))
        let beforeStart = try #require(calendar.date(byAdding: .day, value: -29, to: Self.reference))
        let recent = try (1 ... 28).map { offset in
            try #require(calendar.date(byAdding: .day, value: -offset, to: Self.reference))
        }
        var checkIns = try [
            checkIn(weight: 80, source: .manualEntry, date: beforeStart),
            checkIn(weight: 100, source: .manualEntry, date: atStart),
        ]
        for date in recent where date != atStart {
            try checkIns.append(checkIn(weight: 80, source: .manualEntry, date: date))
        }
        let report = review(checkIns, days: recent + [beforeStart], calendar: calendar)
        #expect(report.estimatedExpenditureKcal != nil)
        #expect(report.estimatedExpenditureKcal.map { $0 > 3000 } == true)
        let result = try #require(report.expenditure)
        #expect(result.approximate95PercentIntervalKcal.lowerBound < result.estimateKcal)
        #expect(result.approximate95PercentIntervalKcal.upperBound > result.estimateKcal)
    }

    @Test("The current local day is excluded from intake averages and coverage")
    func excludesOpenDay() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 3600))
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: Self.reference))
        let report = review([], days: [yesterday, Self.reference], calendar: calendar)
        #expect(report.weeks.reduce(0) { $0 + $1.intakeDays } == 1)
    }

    @Test("A weigh-in after a long gap does not inherit the previous season's trend")
    func weightTrendAfterGap() throws {
        let first = try checkIn(
            weight: 80, source: .manualEntry, date: Self.reference.addingTimeInterval(-120 * 86400)
        )
        let next = try checkIn(weight: 90, source: .manualEntry, date: Self.reference)
        let trend = HistoricalAnalytics3DEngine.computeWeightTrend(readings: first.readings + next.readings)
        let latest = try #require(trend.last?.trendWeightKg)
        #expect(latest > 89.99 && latest <= 90)
    }

    private func review(
        _ checkIns: [MeasurementCheckIn],
        days: [Date],
        calendar: Calendar
    ) -> BodyWeightReview {
        let nutrition = days.map { day in
            DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                nutrition: DailyNutrition(
                    caloriesKcal: 2300,
                    proteinGrams: 110,
                    carbsGrams: 0,
                    fatGrams: 0,
                    targetCaloriesKcal: 2300,
                    targetProteinGrams: 110,
                    reportedFields: [.calories, .protein]
                )
            )
        }
        return BodyWeightReview.build(
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            nutrition: nutrition,
            referenceDate: Self.reference,
            calendar: calendar
        )
    }

    private func checkIn(weight: Double, source: DataSourceKind, date: Date) throws -> MeasurementCheckIn {
        let id = UUID()
        let reading = try BodyMeasurementReading(
            checkInID: id, kind: .weight, value: weight, recordedAt: date, source: source
        )
        return MeasurementCheckIn(id: id, scheduledAt: date, readings: [reading], completedAt: date)
    }
}
