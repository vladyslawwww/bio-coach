import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Personal recap comparisons, body changes, and milestone stories")
struct PersonalRecapBoundaryTests {
    private static var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .gmt
        return cal
    }

    private static func date(year: Int, month: Int, day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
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

    private static func weighIn(_ value: Double, at date: Date, kind: BodyMeasurementKind = .weight) throws
        -> MeasurementCheckIn
    {
        let id = UUID()
        let reading = try BodyMeasurementReading(
            checkInID: id, kind: kind, value: value, recordedAt: date, source: .manualEntry
        )
        return MeasurementCheckIn(id: id, scheduledAt: date, readings: [reading])
    }

    private static func walk(month: Int, day: Int, meters: Double) throws -> ConditioningSession {
        try ConditioningSession(
            activity: "Walk",
            startedAt: date(year: 2026, month: month, day: day),
            durationSeconds: 3000,
            distanceMeters: meters
        )
    }

    @Test("AC-2: prior-period distance and step comparisons appear only when prior period is supported")
    func supportedDistanceAndStepComparisons() throws {
        let now = try Self.date(year: 2026, month: 8, day: 20)
        let walks = try [
            Self.walk(month: 7, day: 5, meters: 4000),
            Self.walk(month: 7, day: 12, meters: 4000),
            Self.walk(month: 7, day: 19, meters: 4000),
            Self.walk(month: 8, day: 3, meters: 8000),
            Self.walk(month: 8, day: 10, meters: 9000),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            cardio: walks, now: now, calendar: Self.calendar
        )
        let august = try #require(PersonalRecap.build(kind: .month, containing: now, input: input))
        let page = try #require(august.pages.first { $0.id == "movement-distance" })
        #expect(page.headline == "17 km on foot.")
        #expect(page.detail.contains("5 km more"))
        #expect(page.bars.count == 2)

        let earlyAug = try Self.date(year: 2026, month: 8, day: 5)
        let earlyInput = HistoricalAnalytics3DEngine.Input.fixture(
            cardio: walks, now: earlyAug, calendar: Self.calendar
        )
        let partialAug = try #require(
            PersonalRecap.build(kind: .month, containing: earlyAug, input: earlyInput)
        )
        let partialPage = try #require(partialAug.pages.first { $0.id == "movement-distance" })
        #expect(partialPage.headline == "8 km on foot." && !partialPage.detail.contains("less"))
        #expect(partialPage.bars.isEmpty)
    }

    @Test("AC-2: exact 0.5 km boundary at completed month end is included")
    func exactHalfKmBoundaryAtMonthEnd() throws {
        let augEnd = try #require(Self.calendar.date(
            from: DateComponents(year: 2026, month: 8, day: 31, hour: 23, minute: 59, second: 59)
        ))
        let tightWalks = try [
            Self.walk(month: 7, day: 5, meters: 4000),
            Self.walk(month: 7, day: 12, meters: 4000),
            Self.walk(month: 7, day: 19, meters: 4000),
            Self.walk(month: 8, day: 3, meters: 4000),
            Self.walk(month: 8, day: 10, meters: 4000),
            Self.walk(month: 8, day: 17, meters: 3500),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            cardio: tightWalks, now: augEnd, calendar: Self.calendar
        )
        let aug = try #require(PersonalRecap.build(kind: .month, containing: augEnd, input: input))
        let page = try #require(aug.pages.first { $0.id == "movement-distance" })
        let halfKm = 0.5.formatted(.number.precision(.fractionLength(0 ... 1)))
        #expect(page.detail.contains("\(halfKm) km less"))
    }

    @Test("AC-2: body page requires 7-day span and meaningful delta, supporting weight and waist")
    func bodyChangePageAndThresholds() throws {
        let now = try Self.date(year: 2026, month: 9, day: 25)
        let checkIns = try [
            Self.weighIn(84.5, at: Self.date(year: 2026, month: 9, day: 2)),
            Self.weighIn(82.0, at: Self.date(year: 2026, month: 9, day: 20)),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            now: now,
            calendar: Self.calendar
        )
        let month = try #require(PersonalRecap.build(kind: .month, containing: now, input: input))
        let body = try #require(month.pages.first { $0.id == "body-change" })
        let expectedDelta = 2.5.formatted(.number.precision(.fractionLength(0 ... 1)))
        #expect(body.headline == "\(expectedDelta) kg lighter.")
        #expect(body.detail.contains("2 check-ins"))

        // Short span (< 7 days) or tiny delta (< 0.3 kg) omits body page
        let tinyCheckIns = try [
            Self.weighIn(84.0, at: Self.date(year: 2026, month: 9, day: 1)),
            Self.weighIn(83.9, at: Self.date(year: 2026, month: 9, day: 20)),
        ]
        let flat = HistoricalAnalytics3DEngine.Input.fixture(
            measurements: MeasurementCheckInSnapshot(checkIns: tinyCheckIns),
            now: now,
            calendar: Self.calendar
        )
        #expect(PersonalRecap.build(kind: .month, containing: now, input: flat) == nil)
    }

    @Test("AC-2: a week needs weigh-ins four days apart before it speaks of a change", arguments: [3, 4])
    func weeklyBodySpan(days: Int) throws {
        // Monday 7 to Sunday 13 September.
        let now = try Self.date(year: 2026, month: 9, day: 13)
        let checkIns = try [
            Self.weighIn(84.0, at: Self.date(year: 2026, month: 9, day: 8)),
            Self.weighIn(83.0, at: Self.date(year: 2026, month: 9, day: 8 + days)),
        ]
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            now: now,
            calendar: Self.calendar
        )
        let week = PersonalRecap.build(kind: .week, containing: now, input: input)
        #expect((week?.pages.contains { $0.id == "body-change" } ?? false) == (days == 4))
    }

    @Test("AC-1/4: milestone recap celebrates earned milestone, short sessions, and next milestone")
    func milestoneRecapIncludesShortSessionsAndNext() throws {
        let now = try Self.date(year: 2026, month: 10, day: 15)
        let workouts = try [
            (1, 20, 60.0), (4, 22, 62.5), (7, 45, 65.0), (11, 20, 67.5), (15, 45, 70.0),
        ].map { day, mins, kg in
            let start = try Self.date(year: 2026, month: 10, day: day)
            return try WorkoutSession(
                startedAt: start,
                durationMinutes: mins,
                sets: [Self.set("Bench Press", kg: kg)],
                recordedEndAt: start.addingTimeInterval(Double(mins) * 60)
            )
        }
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, now: now, calendar: Self.calendar
        )
        let recap = try #require(PersonalRecap.build(kind: .milestone, containing: now, input: input))
        #expect(recap.periodLabel == "5 workouts")
        let headline = try #require(recap.pages.first { $0.id == "milestone-headline" })
        #expect(headline.detail.contains("other earned milestones."))
        #expect(recap.pages.contains { $0.id == "milestone-then-and-now" })
        let shortPage = try #require(recap.pages.first { $0.id == "milestone-short-sessions" })
        #expect(abs((shortPage.bars.first { $0.id == "ms-short" }?.fill ?? 0) - 0.6) < 0.001)
        #expect(abs((shortPage.bars.first { $0.id == "ms-long" }?.fill ?? 0) - 0.4) < 0.001)
        #expect(recap.pages.contains { $0.id == "milestone-next" })
    }

    @Test("AC-1: future calendar period strictly after referenceDate returns nil")
    func futurePeriodReturnsNil() throws {
        let now = try Self.date(year: 2026, month: 4, day: 9)
        let nextMonth = try Self.date(year: 2026, month: 5, day: 5)
        let snap = DailyHealthSnapshot(
            id: "2026-05-05", day: nextMonth, steps: 20000, activeEnergyKcal: 600
        )
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            days: [snap], now: now, calendar: Self.calendar
        )
        #expect(PersonalRecap.build(kind: .month, containing: nextMonth, input: input) == nil)
    }
}
