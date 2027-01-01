import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Weekly check-ins, steps and cardio")
struct MindAndMovementRulesTests {
    /// 2025-10-09 08:53 UTC, a Thursday.
    private let now = Date(timeIntervalSince1970: 1_760_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    private func snapshot(_ offset: Int, steps: Int? = nil, mood: MoodCheckIn? = nil) -> DailyHealthSnapshot {
        let day = now.addingTimeInterval(Double(offset) * 86400)
        return DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
            day: calendar.startOfDay(for: day),
            steps: steps ?? 0,
            activeEnergyKcal: 0,
            mood: mood,
            hasMeasuredSteps: steps != nil
        )
    }

    private func movement(
        _ days: [DailyHealthSnapshot] = [], cardio: [ConditioningSession] = []
    ) throws -> PillarDayDetail {
        let input = HistoricalAnalytics3DEngine.Input
            .fixture(days: days, cardio: cardio, now: now, calendar: calendar)
        return try #require(
            PillarCalendarEngine.range(from: now, to: now, input: input).first?.detail(for: .movement)
        )
    }

    @Test("Five check-ins are enough for the week, and a day without one fills by the week so far")
    func mindWeek() throws {
        let mood = MoodCheckIn(moodScore: 3, energyScore: 3, stressScore: 3)
        func open(_ offsets: [Int], target: Int) throws -> PillarDayDetail {
            let input = HistoricalAnalytics3DEngine.Input.fixture(
                days: offsets.map { snapshot($0, mood: mood) },
                now: now,
                calendar: calendar
            )
            let days = try PillarCalendarEngine.range(
                from: now,
                to: now,
                input: input,
                thresholds: PillarGoalThresholds(weeklyCheckInTarget: target)
            )
            return try #require(days.first?.detail(for: .mind))
        }
        // Sunday's check-in belongs to the week before.
        let short = try open([-4, -3, -1], target: 4)
        #expect(short.status == .open)
        #expect(short.progress == 0.5)
        let enough = try open([-3, -2, -1], target: 3)
        #expect(enough.status == .protected)
        #expect(enough.progress == 1)
        #expect(enough.actualSummary == "Enough for the week, 3 of 3 this week")
    }

    @Test("Movement is met by steps or by cardio, and the two are never added up")
    func cardio() throws {
        func ride(_ minutes: Int, hours: Double = -2) throws -> ConditioningSession {
            try ConditioningSession(
                activity: "Ride",
                startedAt: now.addingTimeInterval(hours * 3600),
                durationSeconds: minutes * 60
            )
        }
        let both = try movement([snapshot(0, steps: 3500)], cardio: [ride(12)])
        #expect(both.progress == 0.5)
        #expect(both.actualSummary == "\(3500.formatted()) steps, 12 min cardio")
        #expect(try movement(cardio: [ride(18), ride(12, hours: -4)]).status == .met)
        // The same ride from two apps.
        #expect(try movement(cardio: [ride(18), ride(20)]).actualSummary.contains("20 min"))
        #expect(try movement(cardio: [ride(30), ride(10, hours: -1.9)]).actualSummary.contains("30 min"))
        #expect(try movement(cardio: [ride(29)]).status != .met)
        #expect(try movement(cardio: [ride(40, hours: 1), ride(40, hours: -30)]).parts.isEmpty)
    }

    @Test("Cardio from Apple Health counts once, and walks are left to the steps")
    func importedCardio() throws {
        func day(_ kind: PlannedActivityKind, owned: Bool) -> DailyHealthSnapshot {
            DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: now, calendar: calendar),
                day: calendar.startOfDay(for: now),
                steps: 0,
                activeEnergyKcal: 0,
                importedActivities: [ImportedActivity(
                    id: UUID(),
                    activityKind: kind,
                    startedAt: now.addingTimeInterval(-7200),
                    durationMinutes: 30,
                    source: .appleHealth,
                    isSpindleOwned: owned
                )],
                hasMeasuredSteps: false
            )
        }
        #expect(try movement([day(.conditioning, owned: false)]).status == .met)
        #expect(try movement([day(.conditioning, owned: true)]).parts.isEmpty)
        #expect(try movement([day(.walk, owned: false)]).parts.isEmpty)
    }
}
