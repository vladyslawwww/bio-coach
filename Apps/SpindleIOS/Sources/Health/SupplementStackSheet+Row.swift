import SpindleDomain
import SwiftUI

extension SupplementStackSheet {
    func supplementRow(item: SupplementSchedule, taken: Bool) -> some View {
        HStack(spacing: SpindleSpacing.sm) {
            Button { Task { await toggleSupplement(item: item, currentlyTaken: taken) } } label: {
                Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(taken ? SpindlePalette.ink : .secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(taken ? "\(item.name) taken, undo" : "Take \(item.name)")

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(taken, color: .secondary)
                if let brand = item.productLabel?.brand {
                    Text(brand).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                }
                if let ingredients = item.productLabel?.ingredients, !ingredients.isEmpty {
                    Text(ingredients.joined(separator: " · ")).font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                Text("\(item.amount) \(item.unit)\(item.notes.map { " · \($0)" } ?? "")")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            Spacer()
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                Task { _ = await wellness.deleteSupplement(id: item.id) }
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }
}
