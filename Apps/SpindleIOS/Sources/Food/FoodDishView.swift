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
        .disabled(isSaving)
        .navigationTitle("Cook a dish")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if !finder.isSearching, !ingredients.isEmpty {
                FoodButton(
                    title: "Save dish",
                    isDisabled: isSaving || draft.dish == nil,
                    problem: problem,
                    action: save
                )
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
            TextField(draft.suggestedName, text: $name)
                .accessibilityLabel("Name of the dish")
                .accessibilityIdentifier(AccessibilityID.foodDishName)
            SpindleDecimalInputRow(
                label: "Cooked weight (g)",
                placeholder: draft.rawWeight?.foodInput ?? "Needed",
                text: $cookedWeight
            )
            .accessibilityIdentifier(AccessibilityID.foodDishWeight)
            if let dish = draft.dish {
                Text("\(dish.facts.energyKcal.kcal) per 100 g. \(dish.facts.macros).")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            } else if draft.doubt == nil {
                Text("Type the cooked weight in grams to save it.").foregroundStyle(SpindlePalette.ink)
            }
            if let doubt = draft.doubt {
                Text(doubt).foregroundStyle(SpindlePalette.ink)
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

    private var draft: FoodDishDraft {
        FoodDishDraft(ingredients: ingredients, name: name, cookedWeight: cookedWeight)
    }

    private func save() {
        guard let dish = draft.dish, !isSaving else { return }
        isSaving = true
        problem = nil
        let cooked = ingredients
        Task {
            do {
                try await health.save(dish)
                health.dishIngredients.removeAll(where: cooked.contains)
                // Not when the back button was faster.
                if path.last == .dish {
                    path = [.amount(dish, .log)]
                }
            } catch {
                problem = "Could not save it. Nothing changed."
                isSaving = false
            }
        }
    }
}
