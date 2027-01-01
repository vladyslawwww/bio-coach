import Foundation
import SpindleDomain

extension DailyNumbers {
    static func hrvInsight(
        today: DailyHealthSnapshot?,
        week: [DailyHealthSnapshot]
    ) -> DailyNumber {
        let hrv = today?.hrvMilliseconds
        let avg = average(week.compactMap(\.hrvMilliseconds))
        let delta = hrv.flatMap { current in avg.map { current - $0 } }
        return DailyNumber(
            id: "hrv",
            title: "Heart rate variability",
            value: hrv.map { String(format: "%.0f ms", $0) } ?? "No data",
            context: avg.map { String(format: "Usually %.0f ms", $0) } ?? "Higher tends to mean rested",
            change: delta.map { String(format: "%+.0f ms", $0) }
        )
    }

    static func restingHeartRateInsight(
        today: DailyHealthSnapshot?,
        week: [DailyHealthSnapshot]
    ) -> DailyNumber {
        let rhr = today?.restingHeartRateBpm
        let avg = average(week.compactMap(\.restingHeartRateBpm))
        let delta = rhr.flatMap { current in avg.map { current - $0 } }
        return DailyNumber(
            id: "rhr",
            title: "Resting heart rate",
            value: rhr.map { String(format: "%.0f bpm", $0) } ?? "No data",
            context: avg.map { String(format: "Usually %.0f bpm", $0) } ?? "Lower tends to mean rested",
            change: delta.map { String(format: "%+.0f bpm", $0) }
        )
    }
}
