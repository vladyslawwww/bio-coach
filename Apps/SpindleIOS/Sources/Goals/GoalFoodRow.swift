import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// The food goal follows from the result. It can still be set by hand.
struct GoalFoodRow: View {
    @Binding var draft: GoalDraft
    let health: HealthStore

    var body: some View {
        GoalRow(pillar: .food, value: value, advice: advice) {
            NavigationLink("Edit") { NutritionGoalsView(health: health) }
                .buttonStyle(SpindleSecondaryButtonStyle())
                .accessibilityLabel("Edit food goals")
        } more: {
            if let corrected = draft.correctedFood {
                Button("Use \(corrected.caloriesKcal.formatted()) kcal") { draft.useCorrectedFood() }
                    .buttonStyle(SpindleSecondaryButtonStyle())
            }
            if let plan = health.nutritionFlex?.targets[health.currentDayId] {
                Text("Your weekly food plan comes first until it ends. Today it asks for "
                    + "\(plan.caloriesKcal.formatted()) kcal.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var value: String {
        guard let food = draft.food else { return "No goal yet" }
        return "\(food.caloriesKcal.formatted()) kcal and \(Int(food.proteinGrams)) g protein a day"
    }

    private var advice: String {
        if let corrected = draft.correctedFood {
            let kcal = "\(corrected.caloriesKcal.formatted()) kcal"
            return draft.hasArrived
                ? "You are there. About \(kcal) keeps you there."
                : "At your weight now, \(kcal) fits this result."
        }
        guard draft.result != nil else { return "Choose a result above, or set it by hand." }
        return draft.body?.measuredKcal == nil
            ? "A first guess from your weight. After four weeks of weigh-ins and food logs, "
            + "it follows what your body really uses."
            : "Worked out from the result above and what your body really used in the last four weeks."
    }
}
