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
}
