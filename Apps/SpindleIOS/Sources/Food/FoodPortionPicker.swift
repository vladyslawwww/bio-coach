import SpindleDomain
import SwiftUI

/// Last time's amount and the food's portions. Tapping a portion again takes one more.
struct FoodPortionPicker: View {
    let food: Food
    let lastAmount: Double?
    @Binding var text: String

    private struct Choice: Identifiable {
        let id: String
        let amount: Double
        /// A piece can be taken several times. Last time's amount cannot.
        let isPiece: Bool
    }

    private var choices: [Choice] {
        let last = lastAmount.map { [Choice(id: "Last time", amount: $0, isPiece: false)] } ?? []
        return last + food.portions.map { Choice(id: $0.name, amount: $0.amount, isPiece: true) }
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(choices) { choice in
                    let count = pieces(of: choice)
                    let name = count > 1 ? "\(count) × \(choice.id)" : choice.id
                    let amount = food.unit.describe(choice.amount * Double(max(count, 1)))
                    Button { choose(choice, count: count) } label: {
                        Text(name) + Text("  \(amount)").fontWeight(.regular)
                    }
                    .buttonStyle(SpindleSecondaryButtonStyle(isSelected: count > 0))
                    .accessibilityLabel("\(name), \(amount)")
                    .accessibilityAddTraits(count > 0 ? .isSelected : [])
                    .accessibilityHint(choice.isPiece ? "Tap again for one more" : "")
                    .accessibilityIdentifier(AccessibilityID.foodPortion)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    /// How many of a portion the typed amount is, or 0 when it is not a whole number of them.
    private func pieces(of choice: Choice) -> Int {
        guard let amount = text.foodNumber, amount > 0 else { return 0 }
        let count = amount / choice.amount
        let whole = count.rounded()
        guard whole >= 1, whole <= 20, abs(count - whole) * choice.amount < 0.01 else { return 0 }
        return choice.isPiece || whole == 1 ? Int(whole) : 0
    }

    private func choose(_ choice: Choice, count: Int) {
        let next = choice.isPiece ? count + 1 : 1
        text = (choice.amount * Double(next)).foodInput
    }
}
