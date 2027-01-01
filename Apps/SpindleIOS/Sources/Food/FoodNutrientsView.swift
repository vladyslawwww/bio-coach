import SpindleDomain
import SpindleSync
import SwiftUI

/// Every nutrient of one day, and how much of the day's food stated it.
struct FoodNutrientsView: View {
    let totals: FoodTotals
    let day: Date

    private static let groups: [(title: String, nutrients: [Nutrient])] = [
        ("Main", [.fiber, .sugars, .saturates, .salt]),
        ("Vitamins", [
            .vitaminA, .vitaminB1, .vitaminB2, .vitaminB3, .vitaminB5, .vitaminB6, .biotin, .folate,
            .vitaminB12, .vitaminC, .vitaminD, .vitaminE, .vitaminK,
        ]),
        ("Minerals", [
            .calcium, .iron, .magnesium, .potassium, .zinc, .phosphorus, .iodine, .selenium, .copper,
        ]),
        ("Fats and other", [
            .monounsaturates, .polyunsaturates, .omega3, .omega6, .cholesterol, .caffeine,
        ]),
    ]

    var body: some View {
        SpindleList {
            if totals.entryCount == 0 {
                Text("Nothing logged, so there is nothing to add up.")
                    .foregroundStyle(SpindlePalette.ink)
            } else {
                Section {
                    Text("""
                    Packs rarely state vitamins and minerals, so you ate at least this much, likely more.
                    """)
                    .foregroundStyle(SpindlePalette.ink)
                }
                ForEach(Self.groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.nutrients, id: \.self, content: row)
                    }
                }
            }
            Section("Sources") {
                if let link = URL(string: "https://world.openfoodfacts.org") {
                    Link("Open Food Facts, Open Database License", destination: link)
                }
                if let link = URL(string: "https://ciqual.anses.fr") {
                    Link(ReferenceFoods.attribution, destination: link)
                }
                Text("Daily references: EU Regulation 1169/2011, and EFSA for fibre.")
            }
            .font(.footnote)
            .foregroundStyle(SpindlePalette.ink)
        }
        .navigationTitle(day.formatted(.dateTime.day().month(.wide)))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ nutrient: Nutrient) -> some View {
        let total = totals.nutrients[nutrient]
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(nutrient.label)
                Spacer()
                Text(total.map { nutrient.describe($0.amount) } ?? "No data")
                    .monospacedDigit()
                    .foregroundStyle(total == nil ? SpindlePalette.inkMuted : SpindlePalette.ink)
            }
            if let total {
                Text(detail(nutrient, total))
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
        }
        .foregroundStyle(SpindlePalette.ink)
        .accessibilityElement(children: .combine)
    }

    private func detail(_ nutrient: Nutrient, _ total: FoodNutrientTotal) -> String {
        let coverage = "Known for \(total.knownEntries) of \(totals.entryCount) foods"
        guard let reference = nutrient.dailyReference else { return coverage }
        let limit = nutrient.describe(reference)
        return "\(coverage). \(nutrient.isLimited ? "Limit" : "Daily reference") \(limit)."
    }
}
