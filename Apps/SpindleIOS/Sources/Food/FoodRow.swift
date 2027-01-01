import SpindleDomain
import SwiftUI

/// A food to pick, with its energy for a stated amount.
struct FoodRow: View {
    let food: Food

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(food.name).foregroundStyle(SpindlePalette.ink)
            Text("\([food.brand, per].compactMap(\.self).joined(separator: ", "))")
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var per: String {
        "\(food.facts.energyKcal.kcal) per \(food.unit.describe(food.unit.basis))"
    }
}
