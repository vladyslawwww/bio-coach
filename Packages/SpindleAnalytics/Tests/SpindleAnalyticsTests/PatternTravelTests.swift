import Foundation
import SpindleDomain
import SpindleTestSupport
import Testing

// WHITEBOX: Findings omit daily totals and cannot expose a single misplaced coffee.
@testable import SpindleAnalytics

struct PatternTravelTests {
    struct Route: Sendable {
        let home: String
        let away: String
        let hour: Int
    }

    @Test("An evening or early lift and coffee keep their local date across travel", arguments: [
        Route(home: "America/New_York", away: "Europe/London", hour: 20),
        Route(home: "Europe/Warsaw", away: "America/New_York", hour: 5),
        Route(home: "Europe/Warsaw", away: "Asia/Tokyo", hour: 19),
    ], [
        Calendar.Identifier.gregorian, .buddhist, .japanese, .persian, .hebrew, .islamicUmmAlQura,
    ])
    func travel(route: Route, identifier: Calendar.Identifier) throws {
        var home = Calendar(identifier: identifier)
        home.timeZone = try #require(TimeZone(identifier: route.home))
        var away = home
        away.timeZone = try #require(TimeZone(identifier: route.away))
        let start = home.startOfDay(for: Date(timeIntervalSince1970: 1_740_000_000))
        var dice = SeededGenerator(seed: 21)
        var snapshots: [DailyHealthSnapshot] = []
        var sessions: [WorkoutSession] = []
        var logs: [CaffeineIntakeLog] = []
        var trained = false
        for index in 0 ..< 120 {
            let day = try #require(home.date(byAdding: .day, value: index, to: start))
            snapshots.append(DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: home),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                sleep: SleepRecord(
                    durationHours: trained ? 8 : 6.5, bedtimeHour24: 23, attributedToWakeDay: true
                )
            ))
            trained = dice.nextDouble(in: 0 ... 1) < 0.5
            if trained {
                let time = try #require(home.date(bySettingHour: route.hour, minute: 30, second: 0, of: day))
                sessions.append(WorkoutSession(startedAt: time, durationMinutes: 45, sets: []))
                try logs.append(CaffeineIntakeLog(milligrams: 80, source: .espresso, loggedAt: time))
            }
        }
        let input = PatternFinder.Input(
            snapshots: snapshots,
            sessions: sessions,
            cardio: [],
            caffeine: logs,
            now: start.addingTimeInterval(122 * 86400),
            calendar: away
        )
        let days = PatternDays(input)
        let expected = DayClock(calendar: home)
        for log in logs {
            let day = expected.day(of: log.loggedAt)
            #expect(days.habits[.caffeine]?[day + 1] == 80)
            #expect(days.outcomes[.training]?[day] == 1)
        }
        #expect(PatternFinder().patterns(in: input).map(\.id) == ["training-sleep"])
    }

    /// Sleep is saved for only some of 90 days, and evening lifts at home were the next day in London.
    @Test("Days without a snapshot keep the date of the time zone around them", arguments: [0.3, 0.5])
    func gaps(share: Double) throws {
        var home = Calendar(identifier: .gregorian)
        home.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        var away = home
        away.timeZone = try #require(TimeZone(identifier: "Europe/London"))
        let start = home.startOfDay(for: Date(timeIntervalSince1970: 1_740_000_000))
        var dice = SeededGenerator(seed: 5)
        var snapshots: [DailyHealthSnapshot] = []
        var times: [Date] = []
        for index in 0 ..< 90 {
            let day = try #require(home.date(byAdding: .day, value: index, to: start))
            if dice.nextDouble(in: 0 ... 1) < share || index == 89 {
                snapshots.append(Self.snapshot(day, calendar: home))
            }
            if dice.nextDouble(in: 0 ... 1) < 0.5, index < 89 {
                try times.append(#require(home.date(bySettingHour: 20, minute: 30, second: 0, of: day)))
            }
        }
        let days = try PatternDays(PatternFinder.Input(
            snapshots: snapshots,
            sessions: times.map { WorkoutSession(startedAt: $0, durationMinutes: 45, sets: []) },
            cardio: [],
            caffeine: times.map { try CaffeineIntakeLog(milligrams: 80, source: .espresso, loggedAt: $0) },
            now: start.addingTimeInterval(92 * 86400),
            calendar: away
        ))
        let expected = DayClock(calendar: home)
        let trained = Set(times.map { expected.day(of: $0) })
        // Around a clock change two time zones can differ, and then the day is left out.
        let found = try #require(days.outcomes[.training])
        #expect(found.filter { $0.value == 1 }.keys.allSatisfy(trained.contains))
        #expect(found.filter { $0.value == 0 }.keys.allSatisfy { !trained.contains($0) })
        #expect(trained.count - found.filter { $0.value == 1 }.count <= 2)
        let coffees = try #require(days.habits[.caffeine])
        #expect(coffees.allSatisfy { trained.contains($0.key - 1) && $0.value == 80 })
    }

    @Test("A lift in a gap between two time zones makes neither day a training or a rest day")
    func unclearDay() throws {
        var home = Calendar(identifier: .gregorian)
        home.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        var away = home
        away.timeZone = try #require(TimeZone(identifier: "Europe/London"))
        let start = home.startOfDay(for: Date(timeIntervalSince1970: 1_750_000_000))
        let first = try #require(home.date(bySettingHour: 12, minute: 0, second: 0, of: start))
        // 20:30 in New York and 01:30 in London, four days later.
        let unclear = try #require(home.date(byAdding: .minute, value: 510 + 4 * 1440, to: first))
        let back = try away.startOfDay(for: #require(away.date(byAdding: .day, value: 8, to: first)))
        let days = PatternDays(PatternFinder.Input(
            snapshots: [Self.snapshot(start, calendar: home), Self.snapshot(back, calendar: away)],
            sessions: [first, unclear].map { WorkoutSession(startedAt: $0, durationMinutes: 45, sets: []) },
            cardio: [],
            caffeine: [],
            now: start.addingTimeInterval(12 * 86400),
            calendar: away
        ))
        let training = try #require(days.outcomes[.training])
        let day = DayClock(calendar: home).day(of: first)
        #expect(training[day] == 1)
        #expect(training[day + 3] == 0)
        #expect(training[day + 4] == nil)
        #expect(training[day + 5] == nil)
        #expect(training[day + 6] == 0)
    }

    private static func snapshot(_ day: Date, calendar: Calendar) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
            day: day,
            steps: 0,
            activeEnergyKcal: 0
        )
    }
}
