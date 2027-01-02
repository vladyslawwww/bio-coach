import SpindleDomain
import SwiftUI

/// The foods logged last. On the day's screen each can be added again with one tap.
struct FoodRecents: View {
    let recents: [RecentFood]
    let open: (Food?) -> Void
    let addAgain: ((Food, Double) -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !recents.isEmpty {
            Section("Recent") {
                ForEach(recents) { recent in
                    typeSize.foodRow {
                        Button { open(recent.food) } label: { FoodRow(food: recent.food) }
                        if let addAgain, let amount = recent.lastAmount {
                            Button("Add \(recent.food.unit.describe(amount))") {
                                addAgain(recent.food, amount)
                            }
                            .buttonStyle(SpindleSecondaryButtonStyle())
                            .accessibilityLabel(
                                "Add \(recent.food.unit.describe(amount)) of \(recent.food.name)"
                            )
                            .accessibilityIdentifier(AccessibilityID.foodAddAgain)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
