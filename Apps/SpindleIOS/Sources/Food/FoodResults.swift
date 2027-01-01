import SpindleDomain
import SpindleSync
import SwiftUI

/// Foods that match the typed words, and two ways on when none does.
struct FoodResults: View {
    let finder: FoodFinder
    let saved: [Food]
    let open: (Food?) -> Void
    let ask: (String) -> Void
    let typeIn: (String) -> Void

    var body: some View {
        let found = finder.results(in: saved)
        let typed = finder.query.trimmingCharacters(in: .whitespaces)
        Section {
            ForEach(found) { food in
                Button { open(food) } label: { FoodRow(food: food) }
                    .accessibilityIdentifier(AccessibilityID.foodResult)
            }
            if found.isEmpty {
                Text("No food called \(typed).").foregroundStyle(SpindlePalette.ink)
            }
        } footer: {
            if found.contains(where: { $0.origin == .referenceTable }) {
                Text("Loose foods: \(ReferenceFoods.attribution).")
            }
        }
        Section {
            Button("Ask Clew to estimate it") { ask("Estimate and log this food: \(typed)") }
                .accessibilityIdentifier(AccessibilityID.foodAskEstimate)
            Button("Type it in") { typeIn(typed) }
        }
        .foregroundStyle(SpindlePalette.ink)
    }
}
