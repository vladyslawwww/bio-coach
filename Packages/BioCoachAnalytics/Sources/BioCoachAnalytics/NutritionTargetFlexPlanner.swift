public import BioCoachDomain
public import Foundation

/// Redistributes a user's approved weekly nutrition target across current and future days.
public enum NutritionTargetFlexPlanner {
    public static func allocate(
        agreement: NutritionTargetAgreement,
        snapshots: [DailyHealthSnapshot],
        reviewedDayIDs: Set<String>,
        lockedTargets: [String: NutritionDailyTarget] = [:],
        today: Date,
        calendar: Calendar
    ) -> NutritionDailyTargetFlexAllocation {
        let inputs = historicalInputs(
            agreement: agreement,
            snapshots: snapshots,
            reviewState: ReviewState(reviewedDayIDs: reviewedDayIDs, lockedTargets: lockedTargets),
            today: today,
            calendar: calendar
        )
        guard !inputs.futureIDs.isEmpty else {
            return NutritionDailyTargetFlexAllocation(
                targets: inputs.targets,
                explanations: [:],
                unallocatedCaloriesKcal: agreement.weeklyCaloriesKcal - inputs.spentCalories,
                unallocatedProteinGrams: agreement.weeklyProteinGrams - inputs.spentProtein
            )
        }
        return futureAllocation(agreement: agreement, inputs: inputs)
    }

    private static func historicalInputs(
        agreement: NutritionTargetAgreement,
        snapshots: [DailyHealthSnapshot],
        reviewState: ReviewState,
        today: Date,
        calendar: Calendar
    ) -> WeekInputs {
        let start = calendar.startOfDay(for: agreement.weekStart)
        let todayStart = calendar.startOfDay(for: today)
        let byID = Dictionary(snapshots.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        var inputs = WeekInputs()
        for offset in 0 ..< 7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            let id = DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar)
            if day >= todayStart {
                inputs.futureIDs.append(id)
            } else if let nutrition = byID[id]?.nutrition {
                inputs.targets[id] = reviewState.lockedTargets[id] ?? NutritionDailyTarget(
                    caloriesKcal: nutrition.targetCaloriesKcal,
                    proteinGrams: nutrition.targetProteinGrams
                )
                if nutrition.isComplete || reviewState.reviewedDayIDs.contains(id) {
                    if nutrition.reportedFields.contains(.calories) {
                        inputs.spentCalories += nutrition.caloriesKcal
                    }
                    if nutrition.reportedFields.contains(.protein) {
                        inputs.spentProtein += nutrition.proteinGrams
                    }
                }
            }
        }
        return inputs
    }

    private static func futureAllocation(
        agreement: NutritionTargetAgreement,
        inputs: WeekInputs
    ) -> NutritionDailyTargetFlexAllocation {
        let days = Double(inputs.futureIDs.count)
        let remainingCalories = agreement.weeklyCaloriesKcal - inputs.spentCalories
        let calorieTargets = distributeCalories(
            remaining: remainingCalories,
            count: inputs.futureIDs.count,
            agreement: agreement
        )
        let protein = min(
            agreement.maximumDailyTarget.proteinGrams,
            max(
                agreement.minimumDailyTarget.proteinGrams,
                (agreement.weeklyProteinGrams - inputs.spentProtein) / days
            )
        )
        var targets = inputs.targets
        var explanations: [String: String] = [:]
        for (index, id) in inputs.futureIDs.enumerated() {
            targets[id] = NutritionDailyTarget(caloriesKcal: calorieTargets[index], proteinGrams: protein)
            explanations[id] = "Adjusted to fit the approved weekly target within your daily bounds."
        }
        return NutritionDailyTargetFlexAllocation(
            targets: targets,
            explanations: explanations,
            unallocatedCaloriesKcal: remainingCalories - calorieTargets.reduce(0, +),
            unallocatedProteinGrams: agreement.weeklyProteinGrams - inputs.spentProtein - protein * days
        )
    }

    private static func distributeCalories(
        remaining: Int,
        count: Int,
        agreement: NutritionTargetAgreement
    ) -> [Int] {
        let raw = Double(remaining) / Double(count)
        let minimum = agreement.minimumDailyTarget.caloriesKcal
        let maximum = agreement.maximumDailyTarget.caloriesKcal
        guard raw >= Double(minimum), raw <= Double(maximum) else {
            let bounded = min(Double(maximum), max(Double(minimum), raw))
            return Array(repeating: Int(bounded.rounded()), count: count)
        }
        let base = Int(raw.rounded(.down))
        let extraDays = remaining - base * count
        return (0 ..< count).map { $0 < extraDays ? base + 1 : base }
    }

    private struct WeekInputs {
        var targets: [String: NutritionDailyTarget] = [:]
        var futureIDs: [String] = []
        var spentCalories = 0
        var spentProtein = 0.0
    }

    private struct ReviewState {
        let reviewedDayIDs: Set<String>
        let lockedTargets: [String: NutritionDailyTarget]
    }
}

public struct NutritionDailyTargetFlexAllocation: Equatable, Sendable {
    public let targets: [String: NutritionDailyTarget]
    public let explanations: [String: String]
    /// Positive values mean target remains unused; negative values mean prior intake exceeded it.
    public let unallocatedCaloriesKcal: Int
    public let unallocatedProteinGrams: Double
}
