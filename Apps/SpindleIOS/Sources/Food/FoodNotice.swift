import SpindleDomain
import SwiftUI

/// What just happened to the food log, with a way back.
enum FoodNotice: Equatable {
    case added(FoodEntry)
    case corrected(from: FoodEntry, to: FoodEntry)
    case deleted(FoodEntry)
    case failed

    var message: String {
        switch self {
        case let .added(entry): "Added \(Self.describe(entry))."
        case let .corrected(_, entry): "Changed to \(Self.describe(entry))."
        case let .deleted(entry): "Deleted \(Self.describe(entry))."
        case .failed: "That could not be saved. Nothing changed."
        }
    }

    private static func describe(_ entry: FoodEntry) -> String {
        "\(entry.foodName), \(entry.unit.describe(entry.amount)), \(entry.facts.energyKcal.kcal)"
    }
}

/// Sits at the bottom edge, so the camera stays where it is for the next item.
struct FoodNoticeBar: View {
    let notice: FoodNotice
    let undo: () -> Void

    var body: some View {
        HStack {
            Text(notice.message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if notice != .failed {
                Button("Undo", action: undo)
                    .font(.callout.weight(.semibold))
                    .underline()
                    .buttonStyle(SpindleTextButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.foodUndo)
            }
        }
        .foregroundStyle(SpindlePalette.ink)
        .padding(.horizontal, SpindleSpacing.md)
        .padding(.vertical, SpindleSpacing.xs)
        .background(.regularMaterial, in: .rect(cornerRadius: SpindleRadius.card))
        .padding(.horizontal, SpindleSpacing.md)
        .onChange(of: notice, initial: true) {
            AccessibilityNotification.Announcement(notice.message).post()
        }
    }
}
