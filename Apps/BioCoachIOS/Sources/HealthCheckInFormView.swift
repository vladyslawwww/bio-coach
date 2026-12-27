import SwiftUI

extension AccessibilityID {
    static let healthMoodStepper = "biocoach.health.moodStepper"
    static let healthEnergyStepper = "biocoach.health.energyStepper"
    static let healthStressStepper = "biocoach.health.stressStepper"
    static let healthSleepHoursField = "biocoach.health.sleepHoursField"
    static let healthSleepBedtimeField = "biocoach.health.sleepBedtimeField"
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
            sleepInputsSection
            nutritionInputsSection
        }
        .font(.subheadline)
    }

    private var sleepInputsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sleep (optional)")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                macroField("Hours slept", text: $draft.sleepHoursText)
                    .accessibilityIdentifier(AccessibilityID.healthSleepHoursField)
                macroField("Bedtime hour", text: $draft.sleepBedtimeText)
                    .accessibilityIdentifier(AccessibilityID.healthSleepBedtimeField)
            }
            Text("Enter 0–24 sleep hours and bedtime as 22.5 for 10:30 PM or 24.5 for 12:30 AM.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var ratingsSection: some View {
        VStack(spacing: BioSpacing.sm) {
            BioMoodPicker(
                title: "Mood",
                selection: $draft.mood,
                options: BioMoodOption.moodScale
            )
            .accessibilityIdentifier(AccessibilityID.healthMoodStepper)
            BioMoodPicker(
                title: "Energy",
                selection: $draft.energy,
                options: BioMoodOption.energyScale
            )
            .accessibilityIdentifier(AccessibilityID.healthEnergyStepper)
            BioMoodPicker(
                title: "Stress",
                selection: $draft.stress,
                options: BioMoodOption.stressScale
            )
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
