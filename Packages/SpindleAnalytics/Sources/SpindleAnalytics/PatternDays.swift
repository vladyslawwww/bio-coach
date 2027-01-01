import Foundation
import SpindleDomain

/// One value per calendar day, keyed by days since the reference date.
typealias DailySeries = [Int: Double]

/// Everything tracked, lined up by calendar day.
struct PatternDays {
    let habits: [PatternHabit: DailySeries]
    let outcomes: [PatternOutcome: DailySeries]
    private let weekends: Set<Int>

    init(_ input: PatternFinder.Input) {
        let clock = DayClock(calendar: input.calendar)
        let today = clock.day(of: input.today)
        let snapshots = input.snapshots.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        let dated = Dictionary(snapshots.map { (clock.day(of: $0.day), $0) }) { $1 }
        let nights = Self.nights(dated)
        let training = Self.training(dated, sessions: input.sessions, today: today, clock: clock)
        let caffeine = Self.caffeine(input.caffeine, clock: clock)

        func series(_ value: (DailyHealthSnapshot) -> Double?) -> DailySeries {
            dated.compactMapValues(value).filter(\.value.isFinite)
        }
        let stress = series { $0.mood.map { Double($0.stressScore) } }
        let mood = series { $0.mood.map { Double($0.moodScore) } }
        // A habit counts towards the day after it. Sleep already belongs to the day someone wakes up.
        habits = [
            .sleep: nights.mapValues(\.durationHours),
            .bedtime: nights.mapValues(Self.bedtime),
            .steps: Self.nextDay(series { $0.hasMeasuredSteps ? Double($0.steps) : nil }),
            .protein: Self.nextDay(series { Self.nutrition($0, .protein)?.proteinGrams }),
            .calories: Self.nextDay(series { Self.nutrition($0, .calories).map { Double($0.caloriesKcal) } }),
            .caffeine: Self.nextDay(caffeine),
            .training: Self.nextDay(training),
            .stress: Self.nextDay(stress),
            .mood: Self.nextDay(mood),
        ]
        outcomes = [
            .mood: mood,
            .energy: series { $0.mood.map { Double($0.energyScore) } },
            .stress: stress,
            .training: training,
            .sleep: nights.mapValues(\.durationHours),
            .hrv: series(\.hrvMilliseconds),
            .restingHeartRate: series(\.restingHeartRateBpm),
            .strength: Self.strength(input.sessions, clock: clock),
        ]
        weekends = Set(dated.keys.filter { clock.isWeekend($0) })
    }

    func isWeekend(_ day: Int) -> Bool {
        weekends.contains(day)
    }

    // MARK: - Series

    private static func nextDay(_ series: DailySeries) -> DailySeries {
        Dictionary(uniqueKeysWithValues: series.map { ($0.key + 1, $0.value) })
    }

    /// Sleep by the day it ended.
    private static func nights(_ dated: [Int: DailyHealthSnapshot]) -> [Int: SleepRecord] {
        var nights: [Int: SleepRecord] = [:]
        for (day, snapshot) in dated {
            guard
                let sleep = snapshot.sleep, sleep.durationHours > 0,
                sleep.durationHours.isFinite else { continue }
            if sleep.attributedToWakeDay == true {
                nights[day] = sleep
            } else if nights[day + 1] == nil, dated[day + 1]?.sleep?.attributedToWakeDay != true {
                nights[day + 1] = sleep
            }
        }
        return nights
    }

    /// Hours after noon, so that 00:30 is later than 23:30.
    private static func bedtime(_ sleep: SleepRecord) -> Double {
        (sleep.bedtimeHour24 + 12).truncatingRemainder(dividingBy: 24)
    }

    private static func nutrition(
        _ snapshot: DailyHealthSnapshot,
        _ field: NutritionField
    ) -> DailyNutrition? {
        snapshot.nutrition.flatMap {
            $0.isPartialDay != true && $0.reportedFields.contains(field) && $0.caloriesKcal > 0 ? $0 : nil
        }
    }

    /// One for a day with training and zero without, from the first training day on.
    private static func training(
        _ dated: [Int: DailyHealthSnapshot],
        sessions: [WorkoutSession],
        today: Int,
        clock: DayClock
    ) -> DailySeries {
        let trained = Set(sessions.map { clock.day(of: $0.startedAt) })
            .union(dated.filter(\.value.didTrain).keys)
        guard let first = trained.min(), first < today else { return [:] }
        return Dictionary(uniqueKeysWithValues: (first ..< today).map { ($0, trained.contains($0) ? 1 : 0) })
    }

    /// Milligrams per day. Days without a log stay unknown, because the user may not have been tracking.
    private static func caffeine(_ logs: [CaffeineIntakeLog], clock: DayClock) -> DailySeries {
        Dictionary(logs.map { (clock.day(of: $0.loggedAt), Double($0.milligrams)) }, uniquingKeysWith: +)
    }

    private static func strength(_ sessions: [WorkoutSession], clock: DayClock) -> DailySeries {
        StrengthTrend.changes(in: Dictionary(grouping: sessions) { clock.day(of: $0.startedAt) })
    }
}

/// Counts calendar days, so a clock change never skips or repeats one.
struct DayClock {
    private let timeZone: TimeZone
    /// Whether the first, second and later days since the reference date are on a weekend. Repeats weekly.
    private let weekends: [Bool]

    init(calendar: Calendar) {
        timeZone = calendar.timeZone
        let noon = Date(timeIntervalSinceReferenceDate: 12 * 3600)
        let start = noon.addingTimeInterval(-Double(calendar.timeZone.secondsFromGMT(for: noon)))
        weekends = (0 ..< 7).map { calendar.isDateInWeekend(start.addingTimeInterval(Double($0) * 86400)) }
    }

    func day(of date: Date) -> Int {
        let local = date.timeIntervalSinceReferenceDate + Double(timeZone.secondsFromGMT(for: date))
        return Int((local / 86400).rounded(.down))
    }

    func isWeekend(_ day: Int) -> Bool {
        weekends[((day % 7) + 7) % 7]
    }
}
