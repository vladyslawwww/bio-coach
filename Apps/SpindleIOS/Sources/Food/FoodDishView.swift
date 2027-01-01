import SpindleDomain
import SwiftUI

/// Home cooking: add what goes in, weigh the pan, then log a plate of it.
struct FoodDishView: View {
    let health: HealthStore
    let finder: FoodFinder
    @Binding var path: [FoodRoute]
    let ask: (String) -> Void

    @State private var name = ""
    @State private var cookedWeight = ""
    @State private var problem: String?
    @State private var isSaving = false

    var body: some View {
        SpindleForm {
            FoodFinderSection(finder: finder, health: health, path: $path, purpose: .ingredient, ask: ask) {
                if !ingredients.isEmpty {
                    ingredientSection
                    cookedSection
                }
            }
        }
        .navigationTitle("Cook a dish")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if !finder.isSearching, !ingredients.isEmpty {
                FoodButton(title: "Save dish", isDisabled: isSaving || dish == nil, action: save)
                    .accessibilityIdentifier(AccessibilityID.foodDishSave)
            }
        }
    }

    private var ingredients: [FoodEntry] {
        health.dishIngredients
    }

    private var ingredientSection: some View {
        Section("Ingredients") {
            ForEach(ingredients) { entry in
                Button { path.append(.correct(entry, .ingredient)) } label: { FoodEntryRow(entry: entry) }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            health.dishIngredients.removeAll { $0.id == entry.id }
                        }
                    }
            }
        }
    }

    private var cookedSection: some View {
        Section {
            TextField(suggestedName, text: $name)
                .accessibilityLabel("Name of the dish")
                .accessibilityIdentifier(AccessibilityID.foodDishName)
            SpindleDecimalInputRow(
                label: "Cooked weight (g)", placeholder: rawWeight?.foodInput ?? "Needed", text: $cookedWeight
            )
            .accessibilityIdentifier(AccessibilityID.foodDishWeight)
            if let dish {
                Text("\(dish.facts.energyKcal.kcal) per 100 g. \(dish.facts.macros).")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            } else if doubt == nil {
                Text("Type the cooked weight in grams to save it.").foregroundStyle(SpindlePalette.ink)
            }
            if let doubt {
                Text(doubt).foregroundStyle(SpindlePalette.ink)
            }
            if let problem {
                Text(problem).foregroundStyle(SpindlePalette.ink)
            }
        } header: {
            Text("Cooked")
        } footer: {
            Text("""
            Weigh the food without the pan. Meat loses about a quarter of its weight. Pasta and rice more \
            than double.
            """)
        }
    }

    /// "Potato, Butter" from the start of each ingredient's name, so that a name is optional.
    private var suggestedName: String {
        ingredients.prefix(3)
            .compactMap { $0.foodName.split(separator: ",").first.map(String.init) }
            .joined(separator: ", ")
    }

    /// What went in, for a dish that keeps its weight, such as a salad. Needs everything in grams.
    private var rawWeight: Double? {
        ingredients.allSatisfy { $0.unit == .grams } ? ingredients.map(\.amount).reduce(0, +) : nil
    }

    private var weight: Double? {
        cookedWeight.isEmpty ? rawWeight : cookedWeight.foodNumber
    }

    /// A lost or extra digit changes every later plate tenfold.
    private var doubt: String? {
        guard let weight, let rawWeight, !(0.3 ... 4).contains(weight / rawWeight) else { return nil }
        return "\(rawWeight.foodAmount) g went in. Check the cooked weight."
    }

    private var dish: Food? {
        guard let weight else { return nil }
        do {
            let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return try Food(
                cooking: typed.isEmpty ? suggestedName : typed,
                from: ingredients,
                cookedWeightGrams: weight
            )
        } catch {
            return nil
        }
    }

    private func save() {
        guard let dish, !isSaving else { return }
        isSaving = true
        problem = nil
        Task {
            do {
                try await health.save(dish)
                health.dishIngredients = []
                path = [.amount(dish, .log)]
            } catch {
                problem = "Could not save it. Nothing changed."
            }
            isSaving = false
        }
    }
}
