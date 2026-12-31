import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    struct NutritionDaySummary {
        let dayID: String
        let date: Date
        let effectiveHydrationMl: Int
        let caloriesKcal: Int?
        let targetCaloriesKcal: Int
        let proteinGrams: Double?
        let targetProteinGrams: Double
        let supplementAdherence: Double?
        let supplementsTaken: Int
        let caffeineMg: Int
        let caffeineLimitMg: Int
    }

    static func buildNutritionBars(days: [NutritionDaySummary], goalMl: Double) -> [SurfaceBarPoint] {
        days.enumerated().flatMap { colIdx, row in
            macroAndHydrationBars(row: row, colIdx: colIdx, goalMl: goalMl)
                + stackAndCaffeineBars(row: row, colIdx: colIdx)
        }
    }

    private static func macroAndHydrationBars(
        row: NutritionDaySummary,
        colIdx: Int,
        goalMl: Double
    ) -> [SurfaceBarPoint] {
        var result: [SurfaceBarPoint] = []
        if row.effectiveHydrationMl > 0 {
            let ratio = min(Double(row.effectiveHydrationMl) / max(goalMl, 1), 1.0)
            result.append(makeSurfaceBar(
                id: "hyd-\(row.dayID)",
                row: (0, "Hydration"),
                col: (colIdx, row.dayID),
                value: ratio,
                meta: ("\(row.effectiveHydrationMl) / \(Int(goalMl)) mL effective", "longevity")
            ))
        }
        if let protein = row.proteinGrams, protein > 0 {
            let ratio = min(protein / max(row.targetProteinGrams, 1), 1.0)
            result.append(makeSurfaceBar(
                id: "pro-\(row.dayID)",
                row: (1, "Protein"),
                col: (colIdx, row.dayID),
                value: ratio,
                meta: (String(format: "%.0f / %.0f g", protein, row.targetProteinGrams), "physique")
            ))
        }
        if let kcal = row.caloriesKcal, kcal > 0 {
            let ratio = min(Double(kcal) / Double(max(row.targetCaloriesKcal, 1)), 1.0)
            result.append(makeSurfaceBar(
                id: "kcal-\(row.dayID)",
                row: (2, "Calories"),
                col: (colIdx, row.dayID),
                value: ratio,
                meta: ("\(kcal) / \(row.targetCaloriesKcal) kcal", "strength")
            ))
        }
        return result
    }

    private static func stackAndCaffeineBars(row: NutritionDaySummary, colIdx: Int) -> [SurfaceBarPoint] {
        var result: [SurfaceBarPoint] = []
        if let adh = row.supplementAdherence {
            result.append(SurfaceBarPoint(
                id: "stack-\(row.dayID)",
                rowIndex: 3,
                columnIndex: colIdx,
                rowLabel: "Stack",
                columnLabel: row.dayID,
                normalizedHeight: adh,
                intensity: adh,
                headline: "Supplements · \(row.dayID)",
                detail: "\(row.supplementsTaken) taken",
                pillarTag: "consistency"
            ))
        }
        if row.caffeineMg > 0 {
            let ratio = min(Double(row.caffeineMg) / Double(max(row.caffeineLimitMg, 1)), 1.0)
            result.append(SurfaceBarPoint(
                id: "caf-\(row.dayID)",
                rowIndex: 4,
                columnIndex: colIdx,
                rowLabel: "Caffeine",
                columnLabel: row.dayID,
                normalizedHeight: ratio,
                intensity: ratio,
                headline: "Caffeine · \(row.dayID)",
                detail: "\(row.caffeineMg) / \(row.caffeineLimitMg) mg",
                pillarTag: "readiness"
            ))
        }
        return result
    }

    static func buildNutritionKPIs(
        days: [NutritionDaySummary], proteinDays: [NutritionDaySummary], goalMl: Double
    ) -> [AnalyticsKPI] {
        let hydDays = days.filter { $0.effectiveHydrationMl > 0 }
        let hydration = hydDays.isEmpty ? nil : hydDays.map(\.effectiveHydrationMl).reduce(0, +) / hydDays
            .count
        let protein = BodyWeightReview.average(proteinDays.compactMap(\.proteinGrams).filter { $0 > 0 })
        let stack = BodyWeightReview.average(days.compactMap(\.supplementAdherence)).map { $0 * 100 }
        return [
            AnalyticsKPI(
                id: "nut-hyd",
                title: "Avg Hydration",
                value: hydration.map { "\($0) mL" } ?? "No data",
                subtitle: "Goal \(Int(goalMl)) mL",
                pillarTag: "longevity",
                numericValue: hydration.map(Double.init),
                unit: "mL"
            ),
            AnalyticsKPI(
                id: "nut-pro",
                title: "Avg Protein",
                value: protein.map { String(format: "%.0f g", $0) } ?? "No data",
                pillarTag: "physique",
                numericValue: protein,
                unit: "g"
            ),
            AnalyticsKPI(
                id: "nut-stack",
                title: "Stack Rate",
                value: stack.map { "\(Int($0.rounded()))%" } ?? "No data",
                pillarTag: "consistency",
                numericValue: stack,
                unit: "percent"
            ),
        ]
    }
}
