import SwiftUI

/// Fast manual calories & macros sheet for non-Fitatu days.
struct QuickNutritionSheet: View {
    @Bindable var health: HealthStore
    let onSaved: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            SpindleForm {
                if let saveError {
                    Section {
                        Text(saveError)
                            .font(.footnote)
                            .foregroundStyle(SpindlePalette.ink)
                    }
                }
                Section("Eaten today") {
                    SpindleDecimalInputRow(
                        label: "Calories (kcal)",
                        placeholder: "e.g. 2350",
                        text: $calories
                    )
                    SpindleDecimalInputRow(label: "Protein (g)", placeholder: "e.g. 165", text: $protein)
                    SpindleDecimalInputRow(label: "Carbs (g)", placeholder: "e.g. 240", text: $carbs)
                    SpindleDecimalInputRow(label: "Fat (g)", placeholder: "e.g. 70", text: $fat)
                }
                Section("Today's goals") {
                    if let target = health.todayNutritionTarget {
                        LabeledContent("Calories", value: "\(target.caloriesKcal.formatted()) kcal")
                        LabeledContent("Protein", value: "\(target.proteinGrams.formatted()) g")
                        if let carbs = target.carbsGrams {
                            LabeledContent("Carbohydrates", value: "\(carbs.formatted()) g")
                        }
                        if let fat = target.fatGrams {
                            LabeledContent("Fat", value: "\(fat.formatted()) g")
                        }
                    }
                    NavigationLink("Nutrition goals") { NutritionGoalsView(health: health) }
                }
                Section {
                    Text("Days that come from Fitatu keep the Fitatu numbers.")
                        .font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
            }
            .navigationTitle("Food")
            .navigationBarTitleDisplayMode(.inline)
            .spindleKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        health.draft.caloriesText = calories
                        health.draft.proteinText = protein
                        health.draft.carbsText = carbs
                        health.draft.fatText = fat
                        Task {
                            if await health.saveCheckIn() {
                                saveError = nil
                                onSaved("Nutrition saved.")
                                dismiss()
                            } else {
                                saveError = "Could not save nutrition. Please try again."
                            }
                        }
                    }
                }
            }
            .onAppear {
                calories = health.draft.caloriesText
                protein = health.draft.proteinText
                carbs = health.draft.carbsText
                fat = health.draft.fatText
            }
        }
    }
}
