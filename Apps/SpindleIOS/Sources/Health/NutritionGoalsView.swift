import SpindleDomain
import SwiftUI

struct NutritionGoalsView: View {
    @Bindable var health: HealthStore
    @Environment(\.dismiss) private var dismiss
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var problem: String?
    @State private var saving = false

    var body: some View {
        SpindleForm {
            Section("Daily goals") {
                SpindleDecimalInputRow(label: "Calories (kcal)", placeholder: "2400", text: $calories)
                SpindleDecimalInputRow(label: "Protein (g)", placeholder: "160", text: $protein)
                SpindleDecimalInputRow(label: "Carbohydrates (g)", placeholder: "Optional", text: $carbs)
                SpindleDecimalInputRow(label: "Fat (g)", placeholder: "Optional", text: $fat)
            }
            if let active = health.nutritionFlex?.targets[health.currentDayId] {
                Section("Today's weekly plan") {
                    Text("\(active.caloriesKcal) kcal · \(active.proteinGrams.formatted()) g protein")
                    Text("The weekly plan supplies calorie and protein targets until it ends.")
                        .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                }
            }
            if let problem {
                Text(problem)
            }
            Button("Save goals") { Task { await save() } }
                .disabled(saving)
        }
        .navigationTitle("Nutrition goals")
        .spindleKeyboardDismiss()
        .onAppear {
            let goals = health.baseNutritionTarget
            calories = String(goals.caloriesKcal)
            protein = goals.proteinGrams.formatted(.number.grouping(.never))
            carbs = goals.carbsGrams?.formatted(.number.grouping(.never)) ?? ""
            fat = goals.fatGrams?.formatted(.number.grouping(.never)) ?? ""
        }
    }

    private func save() async {
        let current = health.baseNutritionTarget
        let integer = calories.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? current.caloriesKcal : tryParse(calories).flatMap(Int.init(exactly:))
        let grams = protein.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? current.proteinGrams : tryParse(protein)
        let carbsGrams = tryParse(carbs)
        let fatGrams = tryParse(fat)
        guard
            let integer, let grams,
            carbs.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || carbsGrams != nil,
            fat.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || fatGrams != nil
        else {
            problem = Self.invalid
            return
        }
        problem = HealthStore.refusal(ofCalories: integer)
        guard problem == nil else { return }
        saving = true
        defer { saving = false }
        let goals = NutritionDailyTarget(
            caloriesKcal: integer, proteinGrams: grams, carbsGrams: carbsGrams, fatGrams: fatGrams
        )
        if await health.saveDailyNutritionGoals(goals) {
            dismiss()
        } else {
            problem = Self.invalid
        }
    }

    private static let invalid = "Enter positive calories and protein, and valid optional carb and fat goals."

    private func tryParse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let number = Double(trimmed.replacingOccurrences(of: ",", with: ".")) {
            return number.isFinite ? number : nil
        }
        return nil
    }
}
