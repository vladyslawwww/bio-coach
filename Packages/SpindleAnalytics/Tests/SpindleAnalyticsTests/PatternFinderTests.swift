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
            snapshots: snapshots,
            sessions: sessions,
            cardio: [],
            caffeine: caffeine,
            now: day(today),
            calendar: calendar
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

    @Test("Needs a link that held for two weeks after the first four")
    func needsEnoughDays() {
        #expect(patterns(sleepDrivenDays(41), today: 41).isEmpty)
        // The 42nd day is today, and today is not over.
        #expect(patterns(sleepDrivenDays(42), today: 41).isEmpty)
        #expect(!patterns(sleepDrivenDays(42), today: 42).isEmpty)
    }

    /// Scans four unrelated series as the year goes by.
    private func isFooledWithinAYear(person: Int, every step: Int) -> Bool {
        var dice = SeededGenerator(seed: UInt64(20000 + person))
        let (sleep, energy) = (dice.series(365, memory: 0.5), dice.series(365, memory: 0.6))
        let (mood, steps) = (dice.series(365, memory: 0.6), dice.series(365, memory: 0.3))
        let days = (0 ..< 365).map { index in
            snapshot(
                index,
                sleep: 7 + sleep[index],
                energy: 3 + energy[index],
                mood: 3 + mood[index],
                steps: Int(8000 + 2000 * steps[index])
            )
        }
        return stride(from: 45, through: 365, by: step).contains {
            !patterns(Array(days[..<$0]), today: $0).isEmpty
        }
    }

    @Test("A year of repeated scans rarely gives a chance finding")
    func chanceStaysRareOverAYear() async {
        let people = 60
        let fooled = await withTaskGroup(of: Bool.self) { group in
            for person in 0 ..< people {
                group.addTask { isFooledWithinAYear(person: person, every: 10) }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(fooled <= people / 20, "\(fooled) of \(people)")
    }

    struct Habitat: Sendable, CustomTestStringConvertible {
        let days: Int
        /// Length of an unrelated cycle in both, or nil for none.
        let cycle: Double?
        let logged: Double

        var testDescription: String {
            "\(days) days, cycle \(cycle.map { "\(Int($0))" } ?? "none"), \(Int(logged * 100))% logged"
        }
    }

    @Test("Unrelated cycles and gaps in the log are not a link", arguments: [
        Habitat(days: 90, cycle: 14, logged: 1),
        Habitat(days: 180, cycle: 14, logged: 1),
        Habitat(days: 180, cycle: 28, logged: 1),
        Habitat(days: 180, cycle: 14, logged: 0.4),
        Habitat(days: 180, cycle: 28, logged: 0.4),
        Habitat(days: 180, cycle: nil, logged: 0.4),
        Habitat(days: 700, cycle: 28, logged: 1),
    ])
    func cyclesAndGaps(habitat: Habitat) {
        let people = 100
        let fooled = (0 ..< people).count { person in
            var dice = SeededGenerator(seed: UInt64(5000 + person))
            func wave() -> [Double] {
                let start = dice.uniform() * 2 * .pi
                let noise = dice.series(habitat.days, memory: habitat.cycle == nil ? 0.8 : 0.3)
                guard let cycle = habitat.cycle else { return noise }
                return noise.enumerated().map {
                    1.2 * sin(2 * .pi * Double($0.offset) / cycle + start) + 0.5 * $0.element
                }
            }
            let (sleep, energy) = (wave(), wave())
            let days = (0 ..< habitat.days).filter { _ in dice.uniform() < habitat.logged }.map {
                snapshot($0, sleep: 7 + sleep[$0], energy: 3 + energy[$0])
            }
            return !patterns(days, today: habitat.days).isEmpty
        }
        #expect(fooled <= people / 20, "\(fooled) of \(people)")
    }

    @Test("A real link is still found when days are missing or repeat")
    func realLinksSurvive() {
        let people = 100
        let found = (0 ..< people).count { person in
            var dice = SeededGenerator(seed: UInt64(9000 + person))
            let sleep = dice.series(120, memory: 0.5)
            let own = dice.series(120, memory: 0.5)
            let days = (0 ..< 120).filter { _ in dice.uniform() < 0.7 }.map {
                snapshot($0, sleep: 7 + sleep[$0], energy: 3 + 0.7 * sleep[$0] + 0.7 * own[$0])
            }
            return patterns(days, today: 120).contains { $0.id == "sleep-energy" }
        }
        #expect(found >= 90, "\(found) of \(people)")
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

extension PatternFinderTests {
    @Test(
        "Days keep their date after a trip",
        arguments: ["Europe/London", "America/Los_Angeles", "Asia/Tokyo"]
    )
    func travel(zone: String) throws {
        var dice = SeededGenerator(seed: 21)
        let trained = (0 ..< 120).map { _ in dice.uniform() < 0.5 }
        let days = trained.indices.map { index in
            DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day(index), calendar: calendar),
                day: day(index),
                steps: 0,
                activeEnergyKcal: 0,
                sleep: SleepRecord(
                    durationHours: (index > 0 && trained[index - 1] ? 8 : 6.5) + 0.4 * dice.normal(),
                    bedtimeHour24: 23,
                    attributedToWakeDay: true
                ),
                workouts: trained[index]
                    ? [WorkoutSession(startedAt: day(index), durationMinutes: 45, sets: [])] : []
            )
        }
        var away = calendar
        away.timeZone = try #require(TimeZone(identifier: zone))
        let found = PatternFinder().patterns(in: .init(
            snapshots: days, sessions: [], cardio: [], caffeine: [], now: day(121), calendar: away
        ))
        #expect(found.map(\.id) == ["training-sleep"])
    }

    @Test("A weekend day without a snapshot is still a weekend day")
    func missingWeekendDays() {
        let people = 100
        let fooled = (0 ..< people).count { person in
            var dice = SeededGenerator(seed: UInt64(7000 + person))
            var days: [DailyHealthSnapshot] = []
            var sessions: [WorkoutSession] = []
            for index in 0 ..< 120 {
                let weekday = calendar.component(.weekday, from: day(index))
                if dice.uniform() < ([1, 7].contains(weekday) ? 0.85 : 0.2) {
                    sessions.append(WorkoutSession(startedAt: day(index), durationMinutes: 45, sets: []))
                }
                let kcal = 2200 + ([6, 7].contains(weekday) ? 700 : 0) + 200 * dice.normal()
                guard weekday != 7 else { continue }
                days.append(DailyHealthSnapshot(
                    id: "day-\(index)",
                    day: day(index),
                    steps: 0,
                    activeEnergyKcal: 0,
                    nutrition: DailyNutrition(
                        caloriesKcal: Int(kcal),
                        proteinGrams: 120,
                        carbsGrams: 250,
                        fatGrams: 70,
                        targetCaloriesKcal: 2400,
                        targetProteinGrams: 120
                    )
                ))
            }
            return !patterns(days, sessions: sessions, today: 120).isEmpty
        }
        #expect(fooled <= people / 20, "\(fooled) of \(people)")
    }

    @Test("A day with only a run is not a rest day, and a day with only a walk is")
    func cardioCounts() {
        func found(_ kind: PlannedActivityKind) -> [CorrelationFinding] {
            var dice = SeededGenerator(seed: 23)
            let active = (0 ..< 80).map { _ in dice.uniform() < 0.5 }
            return patterns(active.indices.map { index in
                DailyHealthSnapshot(
                    id: "day-\(index)",
                    day: day(index),
                    steps: 0,
                    activeEnergyKcal: 0,
                    sleep: SleepRecord(
                        durationHours: (index > 0 && active[index - 1] ? 8 : 6.5) + 0.4 * dice.normal(),
                        bedtimeHour24: 23,
                        attributedToWakeDay: true
                    ),
                    importedActivities: active[index] ? [ImportedActivity(
                        id: UUID(),
                        activityKind: kind,
                        startedAt: day(index),
                        durationMinutes: 30,
                        source: .appleHealth
                    )] : []
                )
            }, today: 80)
        }
        #expect(found(.conditioning).map(\.id) == ["training-sleep"])
        #expect(found(.walk).isEmpty)
    }
}

extension PatternFinderTests {
    @Test("Ten longer nights are enough even with gaps across 107 days")
    func sparseSleepHistory() throws {
        // Only shifts of ±5, ±27, ±28 and ±38 days overlap at least ten times.
        // The first three pairs have exactly ten matches each.
        let logged = [
            0, 1, 5, 8, 11, 16, 23, 26, 27, 39, 42, 44, 45, 47,
            50, 56, 57, 64, 74, 75, 78, 80, 83, 85, 88, 96, 102, 106,
        ]
        let longer = [1, 16, 23, 27, 64, 74, 75, 85, 88, 96]
        func findings(_ nights: [Int]) -> [CorrelationFinding] {
            let days = logged.map { index in
                let rested = nights.contains(index)
                return snapshot(index, sleep: rested ? 8 : 6, energy: rested ? 5 : 2)
            }
            return patterns(days, today: 121)
        }
        let link = try #require(findings(longer).first)
        #expect(link.id == "sleep-energy")
        #expect(link.daysCompared == 28)
        #expect(link.difference == 3)
        #expect(findings(Array(longer.dropLast())).isEmpty)
    }
}
