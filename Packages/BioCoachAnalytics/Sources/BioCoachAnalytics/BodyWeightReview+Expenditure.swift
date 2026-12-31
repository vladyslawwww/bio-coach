import BioCoachDomain
import Foundation

extension BodyWeightReview {
    static func observedExpenditure(
        _ days: [Date: Day],
        referenceDate: Date,
        calendar: Calendar
    ) -> Expenditure? {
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
        let trend = dailyWeightSlope(points)
        let kcalPerKilogram = 7700.0
        let estimate = intake - trend.slope * kcalPerKilogram
        guard estimate.isFinite, (1 ... 10000).contains(estimate) else { return nil }

        // Treat intake sampling and regression residuals as independent. This models sampling
        // variation only. It cannot account for incomplete logging or systematic measurement error.
        let intakeResiduals = calories.reduce(0.0) { $0 + pow($1 - intake, 2) }
        let count = Double(calories.count)
        let intakeMeanVariance = intakeResiduals / ((count - 1) * count)
        let margin = 1.96 * sqrt(intakeMeanVariance + trend.variance * pow(kcalPerKilogram, 2))
        guard margin.isFinite else { return nil }
        return Expenditure(
            estimateKcal: estimate,
            approximate95PercentIntervalKcal: (estimate - margin) ... (estimate + margin),
            intakeDays: calories.count,
            weighInDays: points.count
        )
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

    private static func dailyWeightSlope(
        _ points: [(day: Double, weight: Double)]
    ) -> (slope: Double, variance: Double) {
        let xMean = average(points.map(\.day)) ?? 0
        let yMean = average(points.map(\.weight)) ?? 0
        let covariance = points.reduce(0.0) { $0 + (($1.day - xMean) * ($1.weight - yMean)) }
        let variance = points.reduce(0.0) { $0 + (($1.day - xMean) * ($1.day - xMean)) }
        guard variance > 0 else { return (0, 0) }
        let slope = covariance / variance
        let residuals = points.reduce(0.0) { sum, point in
            let residual = point.weight - yMean - slope * (point.day - xMean)
            return sum + residual * residual
        }
        let slopeVariance = residuals / (Double(points.count - 2) * variance)
        return (slope, slopeVariance)
    }
}
