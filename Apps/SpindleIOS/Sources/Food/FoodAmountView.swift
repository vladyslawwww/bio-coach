import SpindleDomain
import SwiftUI

/// How much of a food. The number pad is open, so a scanned item takes a few digits and one tap.
struct FoodAmountView: View {
    let food: Food
    let lastAmount: Double?
    let purpose: FoodPurpose
    let edit: (Food) -> Void
    let save: (_ amount: Double, _ margin: Double?) async throws -> Void

    @State private var text = ""
    @State private var isGuess = false
    @State private var problem: String?
    @State private var isSaving = false

    /// How far off an amount judged by eye usually is.
    private static let guessMargin = 0.25

    var body: some View {
        SpindleForm {
            FoodAmountSection(food: food, lastAmount: lastAmount, text: $text, submit: submit)
            Section {
                Toggle("Amount is a guess", isOn: $isGuess)
                    .accessibilityIdentifier(AccessibilityID.foodGuess)
            } footer: {
                if isGuess {
                    Text("The day's total will show that this could be off by a quarter.")
                }
            }
            if food.facts.hasConsistentEnergy == false {
                Section {
                    Text("The energy does not match the protein, carbs and fat. Check it against the pack.")
                        .foregroundStyle(SpindlePalette.ink)
                }
            }
            if let problem {
                Text(problem).foregroundStyle(SpindlePalette.ink)
            }
        }
        .navigationTitle(food.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit food") { edit(food) }
                    .accessibilityIdentifier(AccessibilityID.foodEdit)
            }
        }
        .safeAreaInset(edge: .bottom) {
            FoodButton(title: title, isDisabled: amount == nil || isSaving, action: submit)
                .accessibilityIdentifier(AccessibilityID.foodAdd)
        }
    }

    private var amount: Double? {
        text.foodNumber.flatMap { $0 > 0 ? $0 : nil }
    }

    private var title: String {
        guard let amount else { return "Add" }
        return purpose == .log ? "Add \(food.unit.describe(amount))"
            : "Add \(food.unit.describe(amount)) to the dish"
    }

    private func submit() {
        guard let amount, !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await save(amount, isGuess ? Self.guessMargin : nil)
            } catch is DomainValidationError {
                problem = "That amount is too large."
            } catch {
                problem = "Could not save it. Nothing changed."
            }
            isSaving = false
        }
    }
}
