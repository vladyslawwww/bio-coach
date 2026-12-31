import BioCoachDomain
import Foundation

func nutritionTargetFlexHistoryInputs(
    agreement: NutritionTargetAgreement,
    snapshots: [DailyHealthSnapshot],
    reviewState: NutritionFlexReviewState,
    today: Date,
    calendar: Calendar
) -> NutritionTargetFlexWeekInputs {
    let start = calendar.startOfDay(for: agreement.weekStart)
    let todayStart = calendar.startOfDay(for: today)
    let byID = Dictionary(snapshots.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
    var inputs = NutritionTargetFlexWeekInputs()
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
            if
                (nutrition.isComplete && nutrition.isPartialDay != true) || reviewState.reviewedDayIDs
                    .contains(id)
            {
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

struct NutritionFlexReviewState {
    let reviewedDayIDs: Set<String>
    let lockedTargets: [String: NutritionDailyTarget]
}

struct NutritionTargetFlexWeekInputs {
    var targets: [String: NutritionDailyTarget] = [:]
    var futureIDs: [String] = []
    var spentCalories = 0
    var spentProtein = 0.0
}
