import Foundation
import SpindleDomain

/// One value per calendar day, keyed by days since the reference date.
typealias DailySeries = [Int: Double]

/// Everything tracked, lined up by calendar day.
struct PatternDays {
    private(set) var habits: [PatternHabit: DailySeries]
    private(set) var outcomes: [PatternOutcome: DailySeries]
    private let clock: DayClock

    init(_ input: PatternFinder.Input) {
        let clock = DayClock(calendar: input.calendar, snapshots: input.snapshots)
        self.clock = clock
        let today = clock.day(of: input.today)
        let snapshots = input.snapshots.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        let dated = Dictionary(snapshots.map { (clock.day(of: $0), $0) }) { $1 }
        let nights = Self.nights(dated)
        let training = Self.training(
            dated,
            sessions: input.sessions.map(\.startedAt) + input.cardio.map(\.startedAt),
            today: today,
            clock: clock
        )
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
    }

    func isWeekend(_ day: Int) -> Bool {
        clock.isWeekend(day)
    }

    /// What was known this many days earlier.
    func earlier(by count: Int, than today: Int) -> Self {
        var past = self
        past.habits = habits.mapValues { $0.filter { $0.key < today - count } }
        past.outcomes = outcomes.mapValues { $0.filter { $0.key < today - count } }
        return past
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

    /// One for a day with training and zero without, from the first training day on. Neither for the days
    /// between which a workout during travel cannot be told apart.
    private static func training(
        _ dated: [Int: DailyHealthSnapshot],
        sessions: [Date],
        today: Int,
        clock: DayClock
    ) -> DailySeries {
        let logged = sessions.map(clock.loggedDays)
        let trained = Set(logged.filter { $0.count == 1 }.flatMap(\.self))
            .union(dated.filter { isTraining($0.value) }.keys)
        // mutant-equivalent: Starting today would produce the same empty half-open range.
        guard let first = trained.min(), first < today else { return [:] }
        let unclear = Set(logged.flatMap(\.self)).subtracting(trained)
        return Dictionary(uniqueKeysWithValues: (first ..< today).filter { !unclear.contains($0) }
            .map { ($0, trained.contains($0) ? 1 : 0) })
    }

    /// A run or a swim makes a day no rest day. A walk does not.
    static func isTraining(_ snapshot: DailyHealthSnapshot) -> Bool {
        snapshot.didTrain || snapshot.importedActivities.contains {
            $0.activityKind == .gym || $0.activityKind == .conditioning
        }
    }

    /// Milligrams per day. Days without a log stay unknown, because the user may not have been tracking.
    private static func caffeine(_ logs: [CaffeineIntakeLog], clock: DayClock) -> DailySeries {
        let logged = logs.map { (days: clock.loggedDays($0.loggedAt), milligrams: Double($0.milligrams)) }
        let unclear = Set(logged.filter { $0.days.count > 1 }.flatMap(\.days))
        return Dictionary(
            logged.flatMap { log in log.days.map { ($0, log.milligrams) } },
            uniquingKeysWith: +
        )
        .filter { !unclear.contains($0.key) }
    }

    private static func strength(_ sessions: [WorkoutSession], clock: DayClock) -> DailySeries {
        let dated = sessions.compactMap { session in
            let days = clock.loggedDays(session.startedAt)
            return days.count == 1 ? days.first.map { (day: $0, session: session) } : nil
        }
        return StrengthTrend
            .changes(in: Dictionary(grouping: dated, by: \.day).mapValues { $0.map(\.session) })
    }
}

/// Counts calendar days, so a clock change never skips or repeats one.
struct DayClock {
    private let timeZone: TimeZone
    /// Whether the first, second and later days since the reference date are on a weekend. Repeats weekly.
    private let weekends: [Bool]

    private let universal: Calendar
    private let midnights: [DailyHealthSnapshot]

    init(calendar: Calendar, snapshots: [DailyHealthSnapshot] = []) {
        var universal = calendar
        universal.timeZone = .gmt
        self.universal = universal
        midnights = snapshots.sorted { $0.day < $1.day }
        timeZone = calendar.timeZone
        let noon = Date(timeIntervalSinceReferenceDate: 12 * 3600)
        let start = noon.addingTimeInterval(-Double(calendar.timeZone.secondsFromGMT(for: noon)))
        weekends = (0 ..< 7).map { calendar.isDateInWeekend(start.addingTimeInterval(Double($0) * 86400)) }
    }

    /// The date a snapshot was saved under. Its `day` is a midnight, which in a time zone further west is the
    /// evening before.
    func day(of snapshot: DailyHealthSnapshot) -> Int {
        // A saved local midnight is either on the same UTC date or the following civil date.
        // Match against the original calendar without guessing an era from a year number.
        let utc = Int((snapshot.day.timeIntervalSinceReferenceDate / 86400).rounded(.down))
        for candidate in [utc, utc + 1] {
            let date = Date(timeIntervalSinceReferenceDate: Double(candidate) * 86400)
            if DailyHealthSnapshot.dayIdentifier(for: date, calendar: universal) == snapshot.id {
                return candidate
            }
        }
        return day(of: snapshot.day)
    }

    /// The days an event may belong to: the saved day containing it, or else the day it was in the time zones
    /// of the saved days around the gap. Two when those differ. The next midnight can be 23 or 25 hours away.
    func loggedDays(_ date: Date) -> Set<Int> {
        var low = 0
        var high = midnights.count
        while low < high {
            let middle = low + (high - low) / 2
            if midnights[middle].day <= date {
                low = middle + 1
            } else {
                high = middle
            }
        }
        let before = low > 0 ? midnights[low - 1] : nil
        let after = low < midnights.count ? midnights[low] : nil
        if let before {
            let elapsed = date.timeIntervalSince(before.day)
            let isNextSaved = after.map { day(of: $0) == day(of: before) + 1 } == true
            if elapsed < 86400 || (elapsed < 90000 && isNextSaved) {
                return [day(of: before)]
            }
        }
        // After the last saved day the phone may already be in another time zone.
        let here = after == nil ? [day(of: date)] : []
        return Set([before, after].compactMap(\.self).map { day(of: date, where: $0) } + here)
    }

    /// The day in the time zone a snapshot was saved in. Its midnight and its date tell which that was.
    private func day(of date: Date, where snapshot: DailyHealthSnapshot) -> Int {
        let offset = Double(day(of: snapshot)) * 86400 - snapshot.day.timeIntervalSinceReferenceDate
        // The phone's own time zone also knows its clock changes.
        guard offset != Double(timeZone.secondsFromGMT(for: snapshot.day)) else { return day(of: date) }
        return Int(((date.timeIntervalSinceReferenceDate + offset) / 86400).rounded(.down))
    }

    func day(of date: Date) -> Int {
        let local = date.timeIntervalSinceReferenceDate + Double(timeZone.secondsFromGMT(for: date))
        return Int((local / 86400).rounded(.down))
    }

    func isWeekend(_ day: Int) -> Bool {
        weekends[((day % 7) + 7) % 7]
    }
}
