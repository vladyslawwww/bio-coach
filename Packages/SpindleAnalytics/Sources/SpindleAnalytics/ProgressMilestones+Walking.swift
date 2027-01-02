import Foundation
import SpindleDomain

extension ProgressMilestones {
    static let stepThresholds = [
        10000, 25000, 50000, 100_000, 250_000, 500_000, 1_000_000, 2_500_000, 5_000_000, 10_000_000,
    ]
    static let distanceThresholdsKm = [5.0, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000]

    static func stepsTrack(input: HistoricalAnalytics3DEngine.Input) -> TrackBuild? {
        let dailySteps = measuredDailySteps(input: input)
        let total = Int(dailySteps.values.reduce(0, +).rounded())
        guard total > 0 else { return nil }
        let earnedValues = stepThresholds.filter { total >= $0 }
        let target = nextThreshold(after: total, in: stepThresholds, stepAboveMax: 5_000_000)
        let remaining = target - total
        let dates = cumulativeDateRange(
            dailyTotals: dailySteps,
            remaining: Double(remaining),
            window: PaceWindow(windowDays: 56, minDays: 3, minSpanDays: 7, maxRecencyDays: nil),
            input: input
        )
        return TrackBuild(
            item: stepsItem(total: total, target: target, dates: dates, earned: earnedValues),
            earned: earnedValues.reversed().map { value in
                Earned(
                    id: "steps-\(value)",
                    kind: .steps,
                    pillar: .movement,
                    title: "\(value.formatted()) steps",
                    value: Double(value),
                    unit: .steps
                )
            }
        )
    }

    private static func stepsItem(
        total: Int,
        target: Int,
        dates: ClosedRange<Date>?,
        earned: [Int]
    ) -> Item {
        let remaining = target - total
        return Item(
            id: "steps",
            kind: .steps,
            pillar: .movement,
            title: "\(target.formatted()) steps",
            unit: .steps,
            current: Double(total),
            start: 0,
            target: Double(target),
            remaining: Double(remaining),
            progress: Double(total) / Double(target),
            expectedDates: dates,
            earned: earned.map(Double.init),
            remainingText: "\(remaining.formatted()) steps to go",
            doneText: "\(total.formatted()) steps done"
        )
    }

    private static func measuredDailySteps(input: HistoricalAnalytics3DEngine.Input) -> [Date: Double] {
        var dailySteps: [Date: Double] = [:]
        for snapshot in input.healthSnapshots where snapshot.day <= input.referenceDate {
            guard let steps = snapshot.measuredSteps, steps > 0 else { continue }
            let day = input.calendar.startOfDay(for: snapshot.day)
            dailySteps[day] = max(dailySteps[day] ?? 0, Double(steps))
        }
        return dailySteps
    }

    static func distanceTrack(input: HistoricalAnalytics3DEngine.Input) -> TrackBuild? {
        let dailyKm = onFootDailyKilometers(input: input)
        let totalKm = (dailyKm.values.reduce(0, +) * 10).rounded() / 10
        guard totalKm > 0 else { return nil }

        let earnedValues = distanceThresholdsKm.filter { totalKm >= $0 }
        let target = nextDoubleThreshold(after: totalKm, in: distanceThresholdsKm, stepAboveMax: 2500)
        let remaining = max(0, ((target - totalKm) * 10).rounded() / 10)
        let dates = cumulativeDateRange(
            dailyTotals: dailyKm,
            remaining: remaining,
            window: PaceWindow(windowDays: 56, minDays: 2, minSpanDays: 7, maxRecencyDays: nil),
            input: input
        )
        let earnedItems = earnedValues.reversed().map { value in
            Earned(
                id: "distance-\(formatNumber(value))",
                kind: .distanceOnFoot,
                pillar: .movement,
                title: "\(formatNumber(value)) km on foot",
                value: value,
                unit: .kilometers
            )
        }
        return TrackBuild(
            item: Item(
                id: "distance-on-foot",
                kind: .distanceOnFoot,
                pillar: .movement,
                title: "\(formatNumber(target)) km on foot",
                unit: .kilometers,
                current: totalKm,
                start: 0,
                target: target,
                remaining: remaining,
                progress: totalKm / target,
                expectedDates: dates,
                earned: earnedValues,
                remainingText: "\(formatNumber(remaining)) km to go",
                doneText: "\(formatNumber(totalKm)) km behind you"
            ),
            earned: earnedItems
        )
    }

    private static func onFootDailyKilometers(input: HistoricalAnalytics3DEngine.Input) -> [Date: Double] {
        struct SessionKey: Hashable {
            let activity: String
            let minute: Int
            let meters: Int
        }
        var seenIDs: Set<UUID> = []
        var seenEntries: Set<SessionKey> = []
        var dailyKm: [Date: Double] = [:]
        for session in input.cardio where session.startedAt <= input.referenceDate {
            guard
                seenIDs.insert(session.id).inserted,
                isOnFoot(activity: session.activity),
                let meters = session.distanceMeters,
                meters > 0
            else { continue }
            let key = SessionKey(
                activity: session.activity.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                minute: Int((session.startedAt.timeIntervalSince1970 / 60).rounded()),
                meters: Int(meters.rounded())
            )
            guard seenEntries.insert(key).inserted else { continue }
            let day = input.calendar.startOfDay(for: session.startedAt)
            dailyKm[day, default: 0] += meters / 1000
        }
        return dailyKm
    }

    static func isOnFoot(activity: String) -> Bool {
        let name = activity.lowercased()
        let excluded = ["cycl", "bike", "swim", "row", "elliptical", "ski", "kayak", "erg"]
        guard !excluded.contains(where: name.contains) else { return false }
        let included = ["walk", "hike", "hiking", "run", "jog", "trail", "treadmill", "ruck", "on foot"]
        return included.contains(where: name.contains)
    }

    static func nextThreshold(after value: Int, in list: [Int], stepAboveMax: Int) -> Int {
        if let next = list.first(where: { value < $0 }) {
            return next
        }
        let base = list.last ?? stepAboveMax
        let steps = (value - base) / stepAboveMax + 1
        return base + steps * stepAboveMax
    }

    static func nextDoubleThreshold(after value: Double, in list: [Double], stepAboveMax: Double) -> Double {
        if let next = list.first(where: { value < $0 }) {
            return next
        }
        let base = list.last ?? stepAboveMax
        let steps = floor((value - base) / stepAboveMax) + 1
        return base + steps * stepAboveMax
    }

    static func plural(_ count: Int, singular: String, plural: String) -> String {
        "\(count.formatted()) \(count == 1 ? singular : plural)"
    }

    static func formatNumber(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        return rounded.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
