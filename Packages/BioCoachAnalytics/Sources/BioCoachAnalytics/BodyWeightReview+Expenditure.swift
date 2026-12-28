import BioCoachDomain
import Foundation

extension BodyWeightReview {
    static func observedExpenditure(
        _ days: [Date: Day],
        referenceDate: Date,
        calendar: Calendar
    ) -> Double? {
        let today = calendar.startOfDay(for: referenceDate)
        guard let start = calendar.date(byAdding: .day, value: -28, to: today) else { return nil }
        let window = days.keys.filter { start <= $0 && $0 < today }.sorted()
        let calories = window.compactMap { days[$0]?.calories }.map(Double.init)
        let points = weightPoints(window: window, days: days, start: start, calendar: calendar)
        guard
            calories.count >= 21, points.count >= 8,
            let first = points.first, let last = points.last,
            last.day - first.day >= 18,
            let intake = average(calories)
        else { return nil }
        let estimate = intake - (dailyWeightSlope(points) * 7700)
        return estimate.isFinite && (1 ... 10000).contains(estimate) ? estimate : nil
    }

    private static func weightPoints(
        window: [Date],
        days: [Date: Day],
        start: Date,
        calendar: Calendar
    ) -> [(day: Double, weight: Double)] {
        window.compactMap { date in
            guard
                let weight = days[date]?.weight,
                let offset = calendar.dateComponents([.day], from: start, to: date).day
            else { return nil }
            return (Double(offset), weight)
        }
    }

    private static func dailyWeightSlope(_ points: [(day: Double, weight: Double)]) -> Double {
        let xMean = average(points.map(\.day)) ?? 0
        let yMean = average(points.map(\.weight)) ?? 0
        let covariance = points.reduce(0.0) { $0 + (($1.day - xMean) * ($1.weight - yMean)) }
        let variance = points.reduce(0.0) { $0 + (($1.day - xMean) * ($1.day - xMean)) }
        return variance > 0 ? covariance / variance : 0
    }
}
