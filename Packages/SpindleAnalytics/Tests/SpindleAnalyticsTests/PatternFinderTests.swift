import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindleTestSupport
import Testing

private extension SeededGenerator {
    mutating func uniform() -> Double {
        nextDouble(in: 0 ... 1)
    }

    /// Close to a normal curve around zero.
    mutating func normal() -> Double {
        (0 ..< 12).reduce(-6.0) { sum, _ in sum + uniform() }
    }

    /// Each day partly repeats the one before, as real health data does.
    mutating func series(_ count: Int, memory: Double) -> [Double] {
        var last = normal()
        return (0 ..< count).map { _ in
            last = memory * last + (1 - memory * memory).squareRoot() * normal()
            return last
        }
    }
}

@Suite("Patterns across tracked days")
struct PatternFinderTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw") ?? .gmt
        return calendar
    }()

    private func day(_ index: Int) -> Date {
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_760_000_000))
        return calendar.date(byAdding: .day, value: index, to: start) ?? start
    }

    private func snapshot(
        _ index: Int,
        sleep: Double? = nil,
        bedtime: Double = 23,
        energy: Double = 3,
        mood: Double = 3,
        steps: Int = 0
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "day-\(index)",
            day: day(index),
            steps: steps,
            activeEnergyKcal: 0,
            sleep: sleep.map {
                SleepRecord(durationHours: $0, bedtimeHour24: bedtime, attributedToWakeDay: true)
            },
            mood: MoodCheckIn(
                moodScore: Int(mood.rounded()),
                energyScore: Int(energy.rounded()),
                stressScore: 2
            )
        )
    }

    private func patterns(
        _ snapshots: [DailyHealthSnapshot],
        sessions: [WorkoutSession] = [],
        caffeine: [CaffeineIntakeLog] = [],
        today: Int
    ) -> [CorrelationFinding] {
        PatternFinder().patterns(in: .init(
            snapshots: snapshots, sessions: sessions, caffeine: caffeine, now: day(today), calendar: calendar
        ))
    }

    /// Energy follows sleep, with noise.
    private func sleepDrivenDays(_ count: Int) -> [DailyHealthSnapshot] {
        var dice = SeededGenerator(seed: 7)
        return (0 ..< count).map { index in
            let sleep = 7 + dice.normal()
            return snapshot(index, sleep: sleep, energy: 3 + (sleep - 7) + 0.5 * dice.normal())
        }
    }

    @Test("Finds a real link and says what was compared")
    func findsLink() throws {
        let found = try #require(patterns(sleepDrivenDays(60), today: 60).first)
        #expect(found.id == "sleep-energy")
        #expect(found.title == "Sleep and energy")
        #expect(found.daysCompared == 60)
        #expect(found.difference > 1)
        #expect(found.detail.hasPrefix("Energy averaged "))
        #expect(found.detail.contains(" of 5 after nights over "))
        #expect(found.detail.hasSuffix(" of 5 after shorter nights."))
    }

    @Test("Needs four weeks of finished days")
    func needsEnoughDays() {
        #expect(patterns(sleepDrivenDays(27), today: 27).isEmpty)
        // The 28th day is today, and today is not over.
        #expect(patterns(sleepDrivenDays(28), today: 27).isEmpty)
        #expect(!patterns(sleepDrivenDays(28), today: 28).isEmpty)
    }

    @Test("Random data rarely gives a finding, even when days resemble their neighbours")
    func chanceStaysRare() throws {
        let people = 200
        var fooled = 0
        for person in 0 ..< people {
            var dice = SeededGenerator(seed: UInt64(1000 + person))
            let count = 90
            let (sleep, bedtime) = (dice.series(count, memory: 0.5), dice.series(count, memory: 0.5))
            let (energy, mood) = (dice.series(count, memory: 0.6), dice.series(count, memory: 0.6))
            let (steps, coffee) = (dice.series(count, memory: 0.3), dice.series(count, memory: 0.3))
            let days = (0 ..< count).map { index in
                snapshot(
                    index,
                    sleep: 7 + sleep[index],
                    bedtime: 23 + bedtime[index],
                    energy: 3 + energy[index],
                    mood: 3 + mood[index],
                    steps: Int(8000 + 2000 * steps[index])
                )
            }
            let caffeine = try (0 ..< count).map {
                try CaffeineIntakeLog(
                    milligrams: max(1, Int(200 + 60 * coffee[$0])), source: .espresso, loggedAt: day($0)
                )
            }
            let sessions = (0 ..< count).filter { _ in dice.uniform() < 0.4 }
                .map { WorkoutSession(startedAt: day($0), durationMinutes: 45, sets: []) }
            if !patterns(days, sessions: sessions, caffeine: caffeine, today: count).isEmpty {
                fooled += 1
            }
        }
        #expect(fooled <= people / 20, "\(fooled) of \(people)")
    }

    @Test("Two things that both change at weekends are not a link")
    func weekendsExplainIt() {
        var dice = SeededGenerator(seed: 3)
        let days = (0 ..< 120).map { index in
            let lift = calendar.isDateInWeekend(day(index)) ? 1.5 : 0
            return snapshot(
                index, sleep: 7 + lift + 0.5 * dice.normal(), energy: 3 + lift + 0.5 * dice.normal()
            )
        }
        #expect(patterns(days, today: 120).isEmpty)
    }

    @Test("Two things that both drift over months are not a link")
    func trendsExplainIt() {
        var dice = SeededGenerator(seed: 5)
        let days = (0 ..< 120).map { index in
            let drift = Double(index) / 60
            return snapshot(
                index, sleep: 6 + drift + 0.5 * dice.normal(), energy: 2 + drift + 0.5 * dice.normal()
            )
        }
        #expect(patterns(days, today: 120).isEmpty)
    }

    @Test("A difference too small to notice is left out")
    func smallDifference() {
        // Sleep follows yesterday's steps exactly, by minutes.
        var dice = SeededGenerator(seed: 9)
        let steps = (0 ..< 60).map { _ in Int(8000 + 1000 * dice.normal()) }
        let days = steps.indices.map { index in
            snapshot(
                index,
                sleep: 7 + Double(index > 0 ? steps[index - 1] : 8000) / 100_000,
                steps: steps[index]
            )
        }
        #expect(patterns(days, today: 60).isEmpty)
    }

    @Test("Workouts logged in Spindle and the caffeine log count, one day later")
    func usesLogs() throws {
        var dice = SeededGenerator(seed: 11)
        let trained = (0 ..< 80).map { _ in dice.uniform() < 0.5 }
        let days = trained.indices.map { index in
            snapshot(
                index, sleep: (index > 0 && trained[index - 1] ? 8 : 6.5) + 0.4 * dice.normal(), energy: 3
            )
        }
        let workouts = trained.indices.filter { trained[$0] }
            .map { WorkoutSession(startedAt: day($0), durationMinutes: 45, sets: []) }
        let training = try #require(patterns(days, sessions: workouts, today: 80).first)
        #expect(training.id == "training-sleep")
        #expect(training.detail.contains("after training days, and"))

        let caffeine = try trained.indices.map {
            try CaffeineIntakeLog(milligrams: trained[$0] ? 100 : 300, source: .espresso, loggedAt: day($0))
        }
        let coffee = patterns(days, caffeine: caffeine, today: 80).first { $0.id == "caffeine-sleep" }
        #expect((coffee?.difference ?? 0) < -1)
    }

    @Test("The order of days does not matter, and nothing tracked gives nothing")
    func orderAndEmpty() {
        let days = sleepDrivenDays(60)
        #expect(patterns(days.reversed(), today: 60) == patterns(days, today: 60))
        #expect(patterns([], today: 60).isEmpty)
    }
}
