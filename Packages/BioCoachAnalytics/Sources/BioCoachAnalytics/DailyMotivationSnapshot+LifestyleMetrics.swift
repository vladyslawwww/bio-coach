import BioCoachDomain
import Foundation

extension DailyMotivationSnapshot {
    static func buildLifestyleMetrics(
        today: DailyHealthSnapshot?,
        input: HistoricalAnalytics3DEngine.Input
    ) -> [HealthMetricInsight] {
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

    private static func nutritionInsight(today: DailyHealthSnapshot?) -> HealthMetricInsight {
        guard let nutrition = today?.nutrition else {
            return HealthMetricInsight(
                id: "nutrition",
                title: "Nutrition",
                valueText: "Tap to log",
                subtitle: "Calories & protein",
                directionality: .targetRange,
                band: .noData
            )
        }
        let targetProtein = Double(max(1, Int(nutrition.targetProteinGrams)))
        let proteinRatio = nutrition.proteinGrams / targetProtein
        let band: MetricHealthBand = proteinRatio >= 0.9
            ? .optimal
            : (proteinRatio >= 0.7 ? .steady : .needsFocus)
        return HealthMetricInsight(
            id: "nutrition",
            title: "Nutrition",
            valueText: "\(nutrition.caloriesKcal) kcal",
            subtitle: String(format: "%.0f g protein", nutrition.proteinGrams),
            directionality: .targetRange,
            band: band,
            deltaText: "\(Int((proteinRatio * 100).rounded()))% protein",
            isPositiveTrend: proteinRatio >= 0.9
        )
    }

    private static func bodyWeightInsight(
        measurements: MeasurementCheckInSnapshot,
        referenceDate: Date,
        calendar: Calendar
    ) -> HealthMetricInsight {
        let trend = HistoricalAnalytics3DEngine.computeWeightTrend(
            readings: measurements.dailyWeighIns(through: referenceDate, calendar: calendar)
        )
        guard let latest = trend.last else {
            return HealthMetricInsight(
                id: "body",
                title: "Body & Photos",
                valueText: "Tap to log",
                subtitle: "Weight & tape",
                directionality: .targetRange,
                band: .noData
            )
        }
        let previous = trend.dropLast().last
        let delta = previous.map { latest.trendWeightKg - $0.trendWeightKg }
        return HealthMetricInsight(
            id: "body",
            title: "Body & Photos",
            valueText: String(format: "%.1f kg", latest.scaleWeightKg),
            subtitle: String(format: "Trend %.1f kg", latest.trendWeightKg),
            directionality: .targetRange,
            band: .steady,
            deltaText: delta.map { String(format: "%+.1f kg", $0) }
        )
    }

    private static func caffeineInsight(
        wellness: WellnessRoutineSnapshot,
        referenceDate: Date,
        calendar: Calendar
    ) -> HealthMetricInsight {
        let todayLogs = (wellness.caffeineLogs ?? [])
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: referenceDate) }
        let total = todayLogs.reduce(0) { $0 + $1.milligrams }
        let cap = max(1, wellness.effectiveCaffeinePolicy.dailyLimitMg)
        let band: MetricHealthBand = if total == 0 {
            .optimal
        } else if total <= cap {
            .steady
        } else {
            .needsFocus
        }
        return HealthMetricInsight(
            id: "caffeine",
            title: "Caffeine",
            valueText: "\(total) mg",
            subtitle: "Cap \(cap) mg",
            directionality: .lowerIsBetter,
            band: band,
            deltaText: total > cap ? "+\(total - cap) mg over" : "Within cap",
            isPositiveTrend: total <= cap
        )
    }
}
