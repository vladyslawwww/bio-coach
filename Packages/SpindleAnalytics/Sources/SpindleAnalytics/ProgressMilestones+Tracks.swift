import Foundation
import SpindleDomain

extension ProgressMilestones {
    struct TrackBuild {
        let item: Item?
        let earned: [Earned]
    }

    static let workoutThresholds = [1, 5, 10, 25, 50, 100, 150, 200, 250, 500, 1000]
    static let liftThresholdsKg: [Double] = [
        10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 120, 140, 160, 180, 200, 220, 240, 260, 280, 300,
    ]

    static func trainingDaysThisWeek(input: HistoricalAnalytics3DEngine.Input) -> Int {
        let days = workoutDays(input: input)
        let week = input.calendar.dateInterval(of: .weekOfYear, for: input.referenceDate)
        return days.count { week?.contains($0) == true }
    }

    // MARK: - Workouts

    static func workoutTrack(input: HistoricalAnalytics3DEngine.Input) -> TrackBuild? {
        let days = workoutDays(input: input)
        guard !days.isEmpty else { return nil }
        let count = days.count
        let dailyTotals = Dictionary(uniqueKeysWithValues: days.map { ($0, 1.0) })
        let earnedValues = workoutThresholds.filter { count >= $0 }
        let target = nextThreshold(after: count, in: workoutThresholds, stepAboveMax: 500)
        let remaining = target - count
        let dates = cumulativeDateRange(
            dailyTotals: dailyTotals,
            remaining: Double(remaining),
            window: PaceWindow(windowDays: 56, minDays: 2, minSpanDays: 7, maxRecencyDays: nil),
            input: input
        )
        let item = Item(
            id: "workouts",
            kind: .workouts,
            pillar: .strength,
            title: plural(target, singular: "workout", plural: "workouts"),
            unit: .workouts,
            current: Double(count),
            start: 0,
            target: Double(target),
            remaining: Double(remaining),
            progress: Double(count) / Double(target),
            expectedDates: dates,
            earned: earnedValues.map(Double.init),
            remainingText: "\(plural(remaining, singular: "workout", plural: "workouts")) to go",
            doneText: "\(plural(count, singular: "workout", plural: "workouts")) done"
        )
        let earnedItems = earnedValues.reversed().map { value in
            Earned(
                id: "workouts-\(value)",
                kind: .workouts,
                pillar: .strength,
                title: plural(value, singular: "workout", plural: "workouts"),
                value: Double(value),
                unit: .workouts
            )
        }
        return TrackBuild(item: item, earned: earnedItems)
    }

    // MARK: - Body goal

    static func bodyTrack(goal: BodyGoal, input: HistoricalAnalytics3DEngine.Input) -> TrackBuild? {
        guard goal.pacePerWeek > 0 else { return nil }
        let dailyValues = bodyDailyAverages(measure: goal.measure.kind, input: input)
        guard let current = currentBodyAverage(dailyValues, calendar: input.calendar) else { return nil }
        let unit: Unit = goal.measure == .weight ? .kilograms : .centimeters
        let title = "\(formatNumber(goal.target)) \(unit.symbol)"
        if hasEarnedBodyGoal(goal: goal, dailyValues: dailyValues, calendar: input.calendar) {
            return TrackBuild(
                item: nil,
                earned: [Earned(
                    id: "body-\(goal.measure.rawValue)-\(formatNumber(goal.target))",
                    kind: .bodyGoal,
                    pillar: .food,
                    title: title,
                    value: goal.target,
                    unit: unit
                )]
            )
        }
        let losing = goal.target < goal.start
        let remaining = losing ? max(0, current - goal.target) : max(0, goal.target - current)
        let dates = trendDateRange(
            dailyValues: dailyValues,
            distanceToTarget: remaining,
            increasing: !losing,
            window: PaceWindow(windowDays: 56, minDays: 2, minSpanDays: 7, maxRecencyDays: 28),
            input: input
        )
        return TrackBuild(
            item: bodyItem(goal: goal, current: current, unit: unit, dates: dates),
            earned: []
        )
    }

    private static func bodyItem(
        goal: BodyGoal,
        current: Double,
        unit: Unit,
        dates: ClosedRange<Date>?
    ) -> Item {
        let losing = goal.target < goal.start
        let total = abs(goal.target - goal.start)
        let completed = losing ? max(0, goal.start - current) : max(0, current - goal.start)
        let remaining = losing ? max(0, current - goal.target) : max(0, goal.target - current)
        let doneText = completed > 0
            ? "\(formatNumber(completed)) \(unit.symbol) behind you"
            : "At \(formatNumber(current)) \(unit.symbol)"
        return Item(
            id: "body-\(goal.measure.rawValue)",
            kind: .bodyGoal,
            pillar: .food,
            title: "\(formatNumber(goal.target)) \(unit.symbol)",
            unit: unit,
            current: current,
            start: goal.start,
            target: goal.target,
            remaining: remaining,
            progress: total > 0 ? min(1, completed / total) : 0,
            expectedDates: dates,
            earned: [],
            remainingText: "\(formatNumber(remaining)) \(unit.symbol) to go",
            doneText: doneText
        )
    }

    private static func bodyDailyAverages(
        measure: BodyMeasurementKind,
        input: HistoricalAnalytics3DEngine.Input
    ) -> [(day: Date, value: Double)] {
        let readings = input.measurements.selectedTrend(for: measure)
            .filter { $0.recordedAt <= input.referenceDate && measure.accepts($0.value) }
        let grouped = Dictionary(grouping: readings) { input.calendar.startOfDay(for: $0.recordedAt) }
        return grouped.compactMap { day, items -> (day: Date, value: Double)? in
            BodyWeightReview.average(items.map(\.value)).map { (day, $0) }
        }.sorted { $0.day < $1.day }
    }

    private static func currentBodyAverage(
        _ dailyValues: [(day: Date, value: Double)],
        calendar: Calendar
    ) -> Double? {
        guard let latestDay = dailyValues.last?.day else { return nil }
        return sevenDayAverage(endingAt: latestDay, in: dailyValues, calendar: calendar)
    }

    private static func sevenDayAverage(
        endingAt anchor: Date,
        in dailyValues: [(day: Date, value: Double)],
        calendar: Calendar
    ) -> Double? {
        let weekStart = calendar.date(byAdding: .day, value: -6, to: anchor) ?? anchor
        let week = dailyValues.filter { $0.day >= weekStart && $0.day <= anchor }
        return BodyWeightReview.average(week.map(\.value)).map { ($0 * 10).rounded() / 10 }
    }

    private static func hasEarnedBodyGoal(
        goal: BodyGoal,
        dailyValues: [(day: Date, value: Double)],
        calendar: Calendar
    ) -> Bool {
        let startDay = calendar.startOfDay(for: goal.startedOn)
        return dailyValues.contains { entry in
            guard entry.day >= startDay, let average = sevenDayAverage(
                endingAt: entry.day,
                in: dailyValues,
                calendar: calendar
            )
            else { return false }
            return goal.hasArrived(at: average)
        }
    }

    // MARK: - Lifts

    static func liftTracks(input: HistoricalAnalytics3DEngine.Input) -> [TrackBuild] {
        struct LiftHistory {
            let key: String
            var displayName: String
            var dailyBest: [Date: Double]
        }

        var histories: [String: LiftHistory] = [:]
        for session in input.workouts where session.startedAt <= input.referenceDate {
            let day = input.calendar.startOfDay(for: session.startedAt)
            for set in session.sets where !set.isWarmup && set.loadKg > 0 {
                let key = set.exerciseID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    ?? set.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !key.isEmpty else { continue }
                var entry = histories[key] ?? LiftHistory(
                    key: key, displayName: set.exerciseName, dailyBest: [:]
                )
                entry.dailyBest[day] = max(entry.dailyBest[day] ?? 0, set.loadKg)
                histories[key] = entry
            }
        }

        let selected = histories.values
            .sorted { lhs, rhs in
                if lhs.dailyBest.count != rhs.dailyBest.count {
                    return lhs.dailyBest.count > rhs.dailyBest.count
                }
                let lhsMax = lhs.dailyBest.values.max() ?? 0
                let rhsMax = rhs.dailyBest.values.max() ?? 0
                return lhsMax != rhsMax ? lhsMax > rhsMax : lhs.displayName < rhs.displayName
            }
            .prefix(2)

        return selected.compactMap { entry in
            buildLiftTrack(key: entry.key, name: entry.displayName, dailyBest: entry.dailyBest, input: input)
        }
    }

    private static func buildLiftTrack(
        key: String,
        name: String,
        dailyBest: [Date: Double],
        input: HistoricalAnalytics3DEngine.Input
    ) -> TrackBuild? {
        guard let best = dailyBest.values.max() else { return nil }
        let earnedValues = liftThresholds(upTo: best)
        let target = nextLiftThreshold(after: best)
        let remaining = target - best
        let sortedDays = dailyBest.map { (day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
        let dates = liftDateRange(
            sortedDays: sortedDays, best: best, remaining: remaining, input: input
        )
        let earnedItems = earnedValues.reversed().map { value in
            Earned(
                id: "lift-\(key)-\(formatNumber(value))",
                kind: .lift,
                pillar: .strength,
                title: "\(formatNumber(value)) kg \(name)",
                value: value,
                unit: .kilograms
            )
        }
        return TrackBuild(
            item: Item(
                id: "lift-\(key)",
                kind: .lift,
                pillar: .strength,
                title: "\(formatNumber(target)) kg \(name)",
                unit: .kilograms,
                current: best,
                start: 0,
                target: target,
                remaining: remaining,
                progress: target > 0 ? best / target : 0,
                expectedDates: dates,
                earned: earnedValues,
                remainingText: "\(formatNumber(remaining)) kg to go",
                doneText: "\(formatNumber(best)) kg best"
            ),
            earned: earnedItems
        )
    }

    private static func liftDateRange(
        sortedDays: [(day: Date, value: Double)],
        best: Double,
        remaining: Double,
        input: HistoricalAnalytics3DEngine.Input
    ) -> ClosedRange<Date>? {
        let today = input.calendar.startOfDay(for: input.referenceDate)
        let windowStart = input.calendar.date(byAdding: .day, value: -83, to: today) ?? today
        let recentMax = sortedDays.filter { $0.day >= windowStart }.map(\.value).max() ?? 0
        guard recentMax >= best else { return nil }
        return trendDateRange(
            dailyValues: sortedDays,
            distanceToTarget: remaining,
            increasing: true,
            window: PaceWindow(windowDays: 84, minDays: 2, minSpanDays: 7, maxRecencyDays: 56),
            input: input
        )
    }

    private static func workoutDays(input: HistoricalAnalytics3DEngine.Input) -> Set<Date> {
        let dates = input.workouts
            .filter { $0.startedAt <= input.referenceDate && $0.sets.contains { !$0.isWarmup } }
            .map(\.startedAt)
        return Set(dates.map { input.calendar.startOfDay(for: $0) })
    }

    private static func liftThresholds(upTo value: Double) -> [Double] {
        var result = liftThresholdsKg.filter { value >= $0 }
        if let last = liftThresholdsKg.last, value >= last + 20 {
            var next = last + 20
            while next <= value {
                result.append(next)
                next += 20
            }
        }
        return result
    }

    private static func nextLiftThreshold(after value: Double) -> Double {
        if let next = liftThresholdsKg.first(where: { value < $0 }) {
            return next
        }
        let base = liftThresholdsKg.last ?? 300
        let steps = floor((value - base) / 20) + 1
        return base + steps * 20
    }
}
