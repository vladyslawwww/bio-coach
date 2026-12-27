import BioCoachDomain
import SwiftUI

struct NutritionTargetAgreementView: View {
    let store: HealthStore
    @Environment(\.dismiss) private var dismiss
    @State private var weeklyCalories = ""
    @State private var weeklyProtein = ""
    @State private var minimumCalories = ""
    @State private var maximumCalories = ""
    @State private var minimumProtein = ""
    @State private var maximumProtein = ""

    var body: some View {
        Form {
            Section("Weekly targets you approve") {
                TextField("Weekly calories (kcal)", text: $weeklyCalories)
                    .keyboardType(.numberPad).accessibilityIdentifier(AccessibilityID.healthWeeklyCalories)
                TextField("Weekly protein (g)", text: $weeklyProtein)
                    .keyboardType(.decimalPad).accessibilityIdentifier(AccessibilityID.healthWeeklyProtein)
            }
            Section("Daily bounds you approve") {
                TextField("Minimum calories (kcal)", text: $minimumCalories)
                    .keyboardType(.numberPad).accessibilityIdentifier(AccessibilityID.healthMinimumCalories)
                TextField("Maximum calories (kcal)", text: $maximumCalories)
                    .keyboardType(.numberPad).accessibilityIdentifier(AccessibilityID.healthMaximumCalories)
                TextField("Minimum protein (g)", text: $minimumProtein)
                    .keyboardType(.decimalPad).accessibilityIdentifier(AccessibilityID.healthMinimumProtein)
                TextField("Maximum protein (g)", text: $maximumProtein)
                    .keyboardType(.decimalPad).accessibilityIdentifier(AccessibilityID.healthMaximumProtein)
            }
            Section {
                Text(
                    "Future targets move within your bounds. Completed days keep their targets. " +
                        "Any difference that cannot fit stays visible in review."
                )
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Nutrition targets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Approve week") { save() }
                    .disabled(makeAgreement() == nil)
                    .accessibilityIdentifier(AccessibilityID.healthNutritionApprove)
            }
        }
        .onAppear(perform: loadExisting)
    }

    private func save() {
        guard let agreement = makeAgreement() else { return }
        Task {
            await store.saveNutritionAgreement(agreement)
            dismiss()
        }
    }

    private func makeAgreement() -> NutritionTargetAgreement? {
        guard
            let week = store.calendar.dateInterval(of: .weekOfYear, for: store.now())?.start,
            let weeklyCaloriesValue = Int(weeklyCalories),
            let weeklyProteinValue = Double(weeklyProtein),
            let minimumCaloriesValue = Int(minimumCalories),
            let maximumCaloriesValue = Int(maximumCalories),
            let minimumProteinValue = Double(minimumProtein),
            let maximumProteinValue = Double(maximumProtein)
        else { return nil }
        do {
            return try NutritionTargetAgreement(
                weekStart: week,
                weeklyCaloriesKcal: weeklyCaloriesValue,
                weeklyProteinGrams: weeklyProteinValue,
                minimumDailyTarget: NutritionDailyTarget(
                    caloriesKcal: minimumCaloriesValue,
                    proteinGrams: minimumProteinValue
                ),
                maximumDailyTarget: NutritionDailyTarget(
                    caloriesKcal: maximumCaloriesValue,
                    proteinGrams: maximumProteinValue
                )
            )
        } catch {
            return nil
        }
    }

    private func loadExisting() {
        guard let agreement = store.nutritionAgreement else { return }
        weeklyCalories = String(agreement.weeklyCaloriesKcal)
        weeklyProtein = String(agreement.weeklyProteinGrams)
        minimumCalories = String(agreement.minimumDailyTarget.caloriesKcal)
        maximumCalories = String(agreement.maximumDailyTarget.caloriesKcal)
        minimumProtein = String(agreement.minimumDailyTarget.proteinGrams)
        maximumProtein = String(agreement.maximumDailyTarget.proteinGrams)
    }
}
