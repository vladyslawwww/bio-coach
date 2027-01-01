import SpindleDomain
import SwiftUI

/// The amount with its portions, and what it comes to.
struct FoodAmountSection: View {
    let food: Food
    let lastAmount: Double?
    @Binding var text: String
    let submit: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: SpindleSpacing.xs) {
                    TextField("0", text: $text)
                        .font(SpindleType.hero)
                        .monospacedDigit()
                        .keyboardType(.decimalPad)
                        .focused($isFocused)
                        .fixedSize()
                        .accessibilityLabel("Amount in \(food.unit.symbol)")
                        .accessibilityIdentifier(AccessibilityID.foodAmount)
                    Text(food.unit.symbol)
                        .font(SpindleType.display(.title2))
                        .foregroundStyle(SpindlePalette.inkMuted)
                        .accessibilityHidden(true)
                }
                if lastAmount != nil || !food.portions.isEmpty {
                    FoodPortionPicker(food: food, lastAmount: lastAmount, text: $text)
                }
                result
            }
            .padding(.vertical, 4)
        } footer: {
            Text(source)
        }
        .onAppear { isFocused = true }
        .onSubmit(submit)
    }

    @ViewBuilder private var result: some View {
        let facts = scaled
        VStack(alignment: .leading, spacing: 2) {
            Text(facts.map(\.energyKcal.kcal) ?? "Type how much")
                .font(.headline)
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(facts?.macros ?? "\(food.facts.energyKcal.kcal) per \(food.unit.describe(food.unit.basis))")
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
        }
        .foregroundStyle(SpindlePalette.ink)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.foodResultFacts)
    }

    private var scaled: FoodFacts? {
        guard let amount = text.foodNumber, amount > 0 else { return nil }
        do {
            return try food.facts.scaled(by: amount / food.unit.basis)
        } catch {
            return nil
        }
    }

    private var source: String {
        if food.origin == .openFoodFacts {
            return "Contains data from Open Food Facts, available under the Open Database License."
        }
        let margin = food.estimateMargin.map { ", within \(Int(($0 * 100).rounded()))%" } ?? ""
        return food.origin.label + margin
    }
}
