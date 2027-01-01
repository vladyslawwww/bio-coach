import Foundation
import SpindleDomain

extension DailyNumbers {
    static func lifestyle(
        today: DailyHealthSnapshot?,
        input: HistoricalAnalytics3DEngine.Input
    ) -> [DailyNumber] {
        [
            nutritionInsight(today: today),
            bodyWeightInsight(
                measurements: input.measurements,
                referenceDate: input.referenceDate,
                calendar: input.calendar
            ),
            caffeineInsight(
                wellness: input.wellnessSnapshot,
                referenceDate: input.referenceDate,
                calendar: input.calendar
            ),
        ]
    }

    private static func nutritionInsight(today: DailyHealthSnapshot?) -> DailyNumber {
        guard let nutrition = today?.nutrition else {
            return DailyNumber(
                id: "nutrition",
                title: "Nutrition",
                value: "Tap to log",
                context: "Calories & protein"
            )
        }
        let targetProtein = Double(max(1, Int(nutrition.targetProteinGrams)))
        let proteinRatio = nutrition.proteinGrams / targetProtein
        return DailyNumber(
            id: "nutrition",
            title: "Nutrition",
            value: "\(nutrition.caloriesKcal) kcal",
            context: String(format: "%.0f g protein", nutrition.proteinGrams),
            change: "\(Int((proteinRatio * 100).rounded()))% protein"
        )
    }

    private static func bodyWeightInsight(
        measurements: MeasurementCheckInSnapshot,
        referenceDate: Date,
        calendar: Calendar
    ) -> DailyNumber {
        let trend = HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.dailyWeighIns(through: referenceDate, calendar: calendar)
        )
        guard let latest = trend.last else {
            return DailyNumber(
                id: "body",
                title: "Body & Photos",
                value: "Tap to log",
                context: "Weight & tape"
            )
        }
        let previous = trend.dropLast().last
        let delta = previous.map { latest.trendWeightKg - $0.trendWeightKg }
        return DailyNumber(
            id: "body",
            title: "Body & Photos",
            value: String(format: "%.1f kg", latest.scaleWeightKg),
            context: String(format: "Trend %.1f kg", latest.trendWeightKg),
            change: delta.map { String(format: "%+.1f kg", $0) }
        )
    }

    private static func caffeineInsight(
        wellness: WellnessRoutineSnapshot,
        referenceDate: Date,
        calendar: Calendar
    ) -> DailyNumber {
        let todayLogs = wellness.caffeineLogs
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: referenceDate) }
        let total = todayLogs.reduce(0) { $0 + $1.milligrams }
        let cap = max(1, wellness.caffeinePolicy.dailyLimitMg)
        return DailyNumber(
            id: "caffeine",
            title: "Caffeine",
            value: "\(total) mg",
            context: "Cap \(cap) mg",
            change: total > cap ? "+\(total - cap) mg over" : "Within cap"
        )
    }
}
