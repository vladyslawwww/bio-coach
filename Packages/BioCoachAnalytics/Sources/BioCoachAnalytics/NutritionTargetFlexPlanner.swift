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
        let inputs = nutritionTargetFlexHistoryInputs(
            agreement: agreement,
            snapshots: snapshots,
            reviewState: NutritionFlexReviewState(
                reviewedDayIDs: reviewedDayIDs,
                lockedTargets: lockedTargets
            ),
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
        return NutritionTargetFlexFutureAllocator.allocate(agreement: agreement, inputs: inputs)
    }
}

public struct NutritionDailyTargetFlexAllocation: Equatable, Sendable {
    public let targets: [String: NutritionDailyTarget]
    public let explanations: [String: String]
    /// Positive values mean target remains unused; negative values mean prior intake exceeded it.
    public let unallocatedCaloriesKcal: Int
    public let unallocatedProteinGrams: Double
}
