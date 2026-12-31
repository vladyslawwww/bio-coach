import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildNutritionReport(
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        let cutoff = range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
        let goalMl = Double(
            input.wellnessSnapshot.waterRoutine?.dailyGoalMillilitres
                ?? WaterRoutine.defaultDailyGoalMillilitres
        )
        let dailyRows = collectNutritionDays(cutoff: cutoff, input: input)
        let sampled = downsample(dailyRows, maxCount: 10)
        let today = input.calendar.startOfDay(for: input.referenceDate)
        let pastDays = dailyRows.filter { $0.date < today }
        let series = dailyRows.map { row in
            AnalyticsSeriesPoint(
                id: row.dayID,
                date: row.date,
                label: shortDateLabel(row.date, calendar: input.calendar),
                primaryValue: Double(row.effectiveHydrationMl),
                secondaryValue: row.proteinGrams
            )
        }
        return HistoricalAnalyticsLensReport(
            lens: .nutrition,
            range: range,
            sceneTitle: "Hydration, Macros & Stack Adherence",
            sceneSubtitle: "Daily Targets Reached (% of Goal)",
            xAxisLabel: "Date",
            yAxisLabel: "% Goal",
            zAxisLabel: "Metric",
            rowLabels: ["Hydration", "Protein", "Calories", "Stack", "Caffeine"],
            columnLabels: sampled.map { shortDateLabel($0.date, calendar: input.calendar) },
            bars: buildNutritionBars(days: sampled, goalMl: goalMl),
            scatterPoints: [],
            kpis: buildNutritionKPIs(days: dailyRows, proteinDays: pastDays, goalMl: goalMl),
            trendSeries: series,
            primarySeriesName: "Hydration (mL)",
            secondarySeriesName: "Protein (g)",
            summaryInsight: nutritionInsight(days: dailyRows, range: range, input: input)
        )
    }

    private static func collectNutritionDays(
        cutoff: Date?,
        input: Input
    ) -> [NutritionDaySummary] {
        let acc = accumulateNutritionDays(cutoff: cutoff, input: input)
        let stackCount = max(input.wellnessSnapshot.allSupplements.count, 1)
        let cafLimit = input.wellnessSnapshot.effectiveCaffeinePolicy.dailyLimitMg
        return acc.dates.keys.sorted().map { dayID in
            let record = acc.nutrition[dayID]
            let nutrition = record?.isPartialDay == true ? nil : record
            let taken = acc.supps[dayID]?.count ?? 0
            return NutritionDaySummary(
                dayID: dayID,
                date: acc.dates[dayID] ?? input.referenceDate,
                effectiveHydrationMl: acc.hydration[dayID] ?? 0,
                caloriesKcal: nutrition
                    .flatMap { $0.reportedFields.contains(.calories) ? $0.caloriesKcal : nil },
                targetCaloriesKcal: nutrition?.targetCaloriesKcal ?? 2400,
                proteinGrams: nutrition
                    .flatMap { $0.reportedFields.contains(.protein) ? $0.proteinGrams : nil },
                targetProteinGrams: nutrition?.targetProteinGrams ?? 160,
                supplementAdherence: taken > 0 ? min(Double(taken) / Double(stackCount), 1.0) : nil,
                supplementsTaken: taken,
                caffeineMg: acc.caffeine[dayID] ?? 0,
                caffeineLimitMg: cafLimit
            )
        }
    }

    private static func nutritionInsight(
        days: [NutritionDaySummary], range: AnalyticsTimeRange, input: Input
    ) -> String {
        guard !days.isEmpty else {
            return "Log water, beverages, supplements, or nutrition to explore your 3D intake terrain."
        }
        let hydDays = days.filter { $0.effectiveHydrationMl > 0 }.count
        let today = input.calendar.startOfDay(for: input.referenceDate)
        let intakeDays = days.filter { $0.date < today && ($0.caloriesKcal ?? 0) > 0 }.count
        let dayLabel = intakeDays == 1 ? "day" : "days"
        return "Tracked \(hydDays) hydration days and \(intakeDays) past \(dayLabel) with calorie intake "
            + "in \(range.shortLabel)."
    }
}
