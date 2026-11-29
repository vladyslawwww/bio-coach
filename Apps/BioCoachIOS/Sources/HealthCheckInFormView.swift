import SwiftUI

extension AccessibilityID {
    static let healthMoodStepper = "biocoach.health.moodStepper"
    static let healthEnergyStepper = "biocoach.health.energyStepper"
    static let healthStressStepper = "biocoach.health.stressStepper"
    static let healthCaloriesField = "biocoach.health.caloriesField"
    static let healthProteinField = "biocoach.health.proteinField"
    static let healthCarbsField = "biocoach.health.carbsField"
    static let healthFatField = "biocoach.health.fatField"
}

struct HealthCheckInFormView: View {
    @Binding var draft: HealthCheckInDraft

    var body: some View {
        VStack(spacing: 12) {
            ratingsSection
            nutritionInputsSection
        }
        .font(.subheadline)
    }

    private var ratingsSection: some View {
        VStack(spacing: 8) {
            Stepper("Mood: \(draft.mood)/5", value: $draft.mood, in: 1 ... 5)
                .accessibilityIdentifier(AccessibilityID.healthMoodStepper)
            Stepper("Energy: \(draft.energy)/5", value: $draft.energy, in: 1 ... 5)
                .accessibilityIdentifier(AccessibilityID.healthEnergyStepper)
            Stepper("Stress: \(draft.stress)/5", value: $draft.stress, in: 1 ... 5)
                .accessibilityIdentifier(AccessibilityID.healthStressStepper)
        }
    }

    private var nutritionInputsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Manual Nutrition (optional)")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                macroField("kcal", text: $draft.caloriesText)
                    .accessibilityIdentifier(AccessibilityID.healthCaloriesField)
                macroField("Protein g", text: $draft.proteinText)
                    .accessibilityIdentifier(AccessibilityID.healthProteinField)
            }
            HStack(spacing: 8) {
                macroField("Carbs g", text: $draft.carbsText)
                    .accessibilityIdentifier(AccessibilityID.healthCarbsField)
                macroField("Fat g", text: $draft.fatText)
                    .accessibilityIdentifier(AccessibilityID.healthFatField)
            }
        }
    }

    private func macroField(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.roundedBorder)
            .keyboardType(.decimalPad)
    }
}
