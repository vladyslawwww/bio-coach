import Foundation
import SpindleDomain
import Testing

// WHITEBOX: Findings do not show which day a reading was counted on.
@testable import SpindleAnalytics

@Suite("Readings on their calendar day")
struct PatternDaysTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func date(_ day: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: day * 86400)
    }

    private func snapshot(_ id: String, at day: Double, mood: Int = 3) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: date(day),
            steps: 0,
            activeEnergyKcal: 0,
            mood: MoodCheckIn(moodScore: mood, energyScore: 3, stressScore: 2)
        )
    }

    private func input(
        _ snapshots: [DailyHealthSnapshot] = [],
        sessions: [WorkoutSession] = [],
        cardio: [ConditioningSession] = [],
        caffeine: [CaffeineIntakeLog] = [],
        now: Double
    ) -> PatternFinder.Input {
        PatternFinder.Input(
            snapshots: snapshots,
            sessions: sessions,
            cardio: cardio,
            caffeine: caffeine,
            now: date(now),
            calendar: calendar
        )
    }

    private func bench(_ kilograms: Double, at day: Double) throws -> WorkoutSession {
        try WorkoutSession(
            startedAt: date(day),
            durationMinutes: 40,
            sets: [ExerciseSetLog(
                exerciseName: "Bench Press",
                loadKg: kilograms,
                reps: 5,
                rir: 2,
                mindMuscleConnection: 3,
                perceivedTension: 3,
                muscleGroup: .chest
            )]
        )
    }

    @Test("Of two snapshots for one date the later one counts, whatever their order")
    func laterSnapshotWins() {
        let early = snapshot("2001-01-02", at: 1, mood: 1)
        let late = snapshot("2001-01-02", at: 1.1, mood: 5)
        for both in [[early, late], [late, early]] {
            #expect(PatternDays(input(both, now: 4)).outcomes[.mood] == [1: 5])
        }
    }

    @Test("A lift on one clear day is compared with the time before")
    func strengthChange() throws {
        let sessions = try [bench(80, at: 1.5), bench(100, at: 3.5)]
        let strength = try #require(PatternDays(input(sessions: sessions, now: 6)).outcomes[.strength])
        #expect(Array(strength.keys) == [3])
        #expect(abs((strength[3] ?? 0) - 0.25) < 1e-9)
    }

    @Test("Midnight after a saved day starts the next one")
    func midnightIsTheNextDay() {
        let clock = DayClock(
            calendar: calendar, snapshots: [snapshot("2001-01-01", at: 0), snapshot("2001-01-04", at: 3)]
        )
        #expect(clock.loggedDays(date(0.9)) == [0])
        #expect(clock.loggedDays(date(1)) == [1])
    }

    @Test("What was logged at midnight belongs to the unfinished day")
    func midnightIsToday() throws {
        let scanned = try input(
            sessions: [bench(80, at: 3.9), bench(80, at: 4)],
            cardio: [3.9, 4].map {
                try ConditioningSession(activity: "Run", startedAt: date($0), durationSeconds: 1800)
            },
            caffeine: [3.9, 4].map {
                try CaffeineIntakeLog(milligrams: 120, source: .espresso, loggedAt: date($0))
            },
            now: 4.5
        )
        #expect(scanned.sessions.map(\.startedAt) == [date(3.9)])
        #expect(scanned.cardio.map(\.startedAt) == [date(3.9)])
        #expect(scanned.caffeine.map(\.loggedAt) == [date(3.9)])
    }

    @Test("Days logged every other day still give a chance estimate")
    func everyOtherDay() throws {
        let days = (0 ..< 40).map { $0 * 2 }
        let first = (0 ..< 40).map { Double($0 * 7 % 11) }
        let second = (0 ..< 40).map { Double($0 * 7 % 11) + Double($0 * 3 % 5) }
        let link = try #require(PatternStatistics.link(
            first, second, days: days, isWeekend: Array(repeating: false, count: 40)
        ))
        #expect(link.chance.isFinite)
    }
}
