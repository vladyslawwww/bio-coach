import BioCoachDomain
import SwiftUI

extension SupplementStackSheet {
    func supplementRow(item: SupplementSchedule, taken: Bool) -> some View {
        HStack(spacing: BioSpacing.sm) {
            Button { Task { await toggleSupplement(item: item, currentlyTaken: taken) } } label: {
                Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(taken ? BioColor.longevity : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(taken, color: .secondary)
                if let brand = item.productLabel?.brand {
                    Text(brand).font(.caption).foregroundStyle(.secondary)
                }
                if let ingredients = item.productLabel?.ingredients, !ingredients.isEmpty {
                    Text(ingredients.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
                Text("\(item.amount) \(item.unit)\(item.notes.map { " · \($0)" } ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                Task { _ = await wellness.deleteSupplementStackItem(id: item.id) }
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }
}
