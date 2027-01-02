import Foundation
import SpindleDomain

extension ProgressMilestones {
    static let stepThresholds = [
        10000, 25000, 50000, 100_000, 250_000, 500_000, 1_000_000, 2_500_000, 5_000_000, 10_000_000,
    ]
    static let distanceThresholdsKm = [5.0, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000]
    private static let maxSafeMeters = Double(Int.max / 4000)

    static func stepsTrack(input: HistoricalAnalytics3DEngine.Input) -> TrackBuild? {
        let dailySteps = measuredDailySteps(input: input)
        let total = dailySteps.values.reduce(0) { sum, daySteps in
            let (next, overflow) = sum.addingReportingOverflow(daySteps)
            return overflow ? Int.max : next
        }
        guard total > 0 else { return nil }
        let earnedValues = earnedIntThresholds(upTo: total, in: stepThresholds, stepAboveMax: 5_000_000)
        let target = nextThreshold(after: total, in: stepThresholds, stepAboveMax: 5_000_000)
        let remaining = max(0, target - total)
        let dates = cumulativeDateRange(
            dailyTotals: dailySteps.mapValues(Double.init),
            remaining: Double(remaining),
            window: PaceWindow(windowDays: 56, minDays: 3, minSpanDays: 7, maxRecencyDays: 28),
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
        let remaining = max(0, target - total)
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

    private static func measuredDailySteps(input: HistoricalAnalytics3DEngine.Input) -> [Date: Int] {
        var dailySteps: [Date: Int] = [:]
        for snapshot in input.healthSnapshots where snapshot.day <= input.referenceDate {
            guard let steps = snapshot.measuredSteps, steps > 0 else { continue }
            let day = input.calendar.startOfDay(for: snapshot.day)
            dailySteps[day] = max(dailySteps[day] ?? 0, steps)
        }
        return dailySteps
    }

    static func distanceTrack(input: HistoricalAnalytics3DEngine.Input) -> TrackBuild? {
        let dailyMillimeters = onFootDailyMillimeters(input: input)
        let totalMillimeters = dailyMillimeters.values.reduce(0) { sum, mm in
            let (next, overflow) = sum.addingReportingOverflow(mm)
            return overflow ? Int.max : next
        }
        guard totalMillimeters > 0 else { return nil }

        // Evaluate thresholds from exact floored millimeters so 4,999.6 m never rounds up to 5 km,
        // while exact 5,000.0 m across multiple walks equals 5,000,000 mm -> 5.0 km.
        let rawTotalKm = Double(totalMillimeters) / 1_000_000.0
        let earnedValues = earnedDoubleThresholds(
            upTo: rawTotalKm, in: distanceThresholdsKm, stepAboveMax: 2500, maxExtra: 50
        )
        let target = nextDoubleThreshold(after: rawTotalKm, in: distanceThresholdsKm, stepAboveMax: 2500)
        let remaining = max(0, target - rawTotalKm)
        let dates = cumulativeDateRange(
            dailyTotals: dailyMillimeters.mapValues { Double($0) / 1_000_000.0 },
            remaining: remaining,
            window: PaceWindow(windowDays: 56, minDays: 2, minSpanDays: 7, maxRecencyDays: 28),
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
            item: distanceItem(totalKm: rawTotalKm, target: target, dates: dates, earned: earnedValues),
            earned: earnedItems
        )
    }

    private static func distanceItem(
        totalKm: Double,
        target: Double,
        dates: ClosedRange<Date>?,
        earned: [Double]
    ) -> Item {
        let rawRemaining = max(0, target - totalKm)
        let displayRemaining = max(0.01, (rawRemaining * 100).rounded() / 100)
        let displayTotal = min(target - displayRemaining, (totalKm * 100).rounded() / 100)
        return Item(
            id: "distance-on-foot",
            kind: .distanceOnFoot,
            pillar: .movement,
            title: "\(formatNumber(target)) km on foot",
            unit: .kilometers,
            current: displayTotal,
            start: 0,
            target: target,
            remaining: displayRemaining,
            progress: totalKm / target,
            expectedDates: dates,
            earned: earned,
            remainingText: "\(formatNumber(displayRemaining)) km to go",
            doneText: "\(formatNumber(displayTotal)) km behind you"
        )
    }

    static func onFootDailyMillimeters(
        input: HistoricalAnalytics3DEngine.Input,
        from start: Date? = nil,
        before exclusiveEnd: Date? = nil
    ) -> [Date: Int] {
        struct SessionKey: Hashable {
            let activity: String
            let minute: Int
            let millimeters: Int
        }
        var seenIDs: Set<UUID> = []
        var seenEntries: Set<SessionKey> = []
        var dailyMillimeters: [Date: Int] = [:]
        for session in input.cardio where session.startedAt <= input.referenceDate {
            if let start, session.startedAt < start {
                continue
            }
            if let exclusiveEnd, session.startedAt >= exclusiveEnd {
                continue
            }
            guard
                seenIDs.insert(session.id).inserted,
                isOnFoot(activity: session.activity),
                let rawMeters = session.distanceMeters,
                rawMeters.isFinite,
                rawMeters > 0
            else { continue }
            // mutant-equivalent: maxSafeMeters equals Int.max / 4000 so both branches yield Int.max / 4
            let mm = rawMeters >= maxSafeMeters ? Int.max / 4 : max(1, Int(floor(rawMeters * 1000)))
            let key = SessionKey(
                activity: session.activity.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                minute: Int(floor(session.startedAt.timeIntervalSince1970 / 60)),
                millimeters: mm
            )
            guard seenEntries.insert(key).inserted else { continue }
            let day = input.calendar.startOfDay(for: session.startedAt)
            let (next, overflow) = (dailyMillimeters[day] ?? 0).addingReportingOverflow(mm)
            dailyMillimeters[day] = overflow ? Int.max : next
        }
        return dailyMillimeters
    }

    static func isOnFoot(activity: String) -> Bool {
        let name = activity.lowercased()
        let excluded = ["cycl", "bike", "ride", "riding", "swim", "row", "elliptical", "ski", "kayak", "erg"]
        guard !excluded.contains(where: name.contains) else { return false }
        let included = ["walk", "hike", "hiking", "run", "jog", "treadmill", "ruck", "on foot"]
        return included.contains(where: name.contains)
    }

    static func earnedIntThresholds(upTo value: Int, in list: [Int], stepAboveMax: Int) -> [Int] {
        var result = list.filter { value >= $0 }
        guard let base = list.last, value >= base, stepAboveMax > 0 else { return result }
        let extraCount = min(50, (value - base) / stepAboveMax)
        if extraCount > 0 {
            for index in 1 ... extraCount {
                let (next, overflow) = base.addingReportingOverflow(index * stepAboveMax)
                if overflow {
                    break
                }
                result.append(next)
            }
        }
        return result
    }

    static func earnedDoubleThresholds(
        upTo value: Double,
        in list: [Double],
        stepAboveMax: Double,
        maxExtra: Int
    ) -> [Double] {
        var result = list.filter { value >= $0 }
        guard let base = list.last, value >= base, stepAboveMax > 0 else { return result }
        let rawSteps = floor((value - base) / stepAboveMax)
        let extraCount = min(maxExtra, Int(min(rawSteps, Double(maxExtra))))
        if extraCount > 0 {
            for index in 1 ... extraCount {
                result.append(base + Double(index) * stepAboveMax)
            }
        }
        return result
    }

    static func nextThreshold(after value: Int, in list: [Int], stepAboveMax: Int) -> Int {
        if let next = list.first(where: { value < $0 }) {
            return next
        }
        let base = list.last ?? stepAboveMax
        let steps = (value - base) / stepAboveMax + 1
        let (delta, mulOverflow) = steps.multipliedReportingOverflow(by: stepAboveMax)
        guard !mulOverflow else { return Int.max }
        let (next, addOverflow) = base.addingReportingOverflow(delta)
        return addOverflow ? Int.max : next
    }

    static func nextDoubleThreshold(after value: Double, in list: [Double], stepAboveMax: Double) -> Double {
        if let next = list.first(where: { value < $0 }) {
            return next
        }
        let base = list.last ?? stepAboveMax
        let steps = floor((value - base) / stepAboveMax) + 1
        let next = base + steps * stepAboveMax
        return next.isFinite ? next : value
    }

    static func plural(_ count: Int, singular: String, plural: String) -> String {
        "\(count.formatted()) \(count == 1 ? singular : plural)"
    }

    static func formatNumber(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        return rounded.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
