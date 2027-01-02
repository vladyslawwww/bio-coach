import SpindleDomain
import SwiftUI

/// The amount with its portions, and what it comes to.
struct FoodAmountSection: View {
    let food: Food
    let lastAmount: Double?
    @Binding var text: String
    let submit: () -> Void
    @State private var selection: TextSelection?
    @FocusState private var isFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Enough for 9999,99, and short enough for the largest text size.
    private static let longestAmount = 7

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                if typeSize.isAccessibilitySize {
                    Text(food.name)
                        .font(SpindleType.display(.title3))
                        .foregroundStyle(SpindlePalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .firstTextBaseline, spacing: SpindleSpacing.xs) {
                    TextField("0", text: $text, selection: $selection)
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
        .onChange(of: isFocused) {
            // A correction replaces the old amount, so the first digit typed clears it.
            selection = TextSelection(range: text.startIndex ..< text.endIndex)
        }
        .onChange(of: text) {
            text = String(text.prefix(Self.longestAmount))
        }
        .onSubmit(submit)
    }

    @ViewBuilder private var result: some View {
        let facts = scaled
        VStack(alignment: .leading, spacing: 2) {
            Text(facts
                .map(\.energyKcal.kcal) ?? (isTooMuch ? "Too much. Check the amount." : "Type how much"))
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
        guard let amount = text.foodAmount(in: food.unit) else { return nil }
        do {
            return try food.facts.scaled(by: amount / food.unit.basis)
        } catch {
            return nil
        }
    }

    private var isTooMuch: Bool {
        (text.foodNumber ?? 0) > food.unit.mostAtOnce
    }

    private var source: String {
        if food.origin == .openFoodFacts {
            return "Contains data from Open Food Facts, available under the Open Database License."
        }
        let margin = food.estimateMargin.map { ", within \(Int(($0 * 100).rounded()))%" } ?? ""
        return food.origin.label + margin
    }
}
