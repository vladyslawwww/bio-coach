import SpindleDomain
import SpindlePersistence
import SwiftUI

/// What just happened to the food log, with a way back.
struct FoodNotice: Equatable {
    static let failed = Self(message: "That could not be saved. Nothing changed.")
    static let changedSince = Self(message: "It changed again since, so it was left as it is.")
    static let undone = Self(message: "Undone.")

    let message: String
    var undo: FoodLogChange?

    static func added(_ entry: FoodEntry, _ change: FoodLogChange) -> Self {
        Self(message: "Added \(describe(entry)).", undo: change)
    }

    static func corrected(_ entry: FoodEntry, _ change: FoodLogChange) -> Self {
        Self(message: "Changed to \(describe(entry)).", undo: change)
    }

    static func deleted(_ entry: FoodEntry, _ change: FoodLogChange) -> Self {
        Self(message: "Deleted \(describe(entry)).", undo: change)
    }

    static func deleted(_ food: Food, _ change: FoodLogChange) -> Self {
        Self(message: "Deleted \(food.name) from your foods. What you ate stays.", undo: change)
    }

    private static func describe(_ entry: FoodEntry) -> String {
        "\(entry.foodName), \(entry.unit.describe(entry.amount)), \(entry.facts.energyKcal.kcal)"
    }
}

/// Sits at the bottom edge, so the camera stays where it is for the next item.
struct FoodNoticeBar: View {
    let notice: FoodNotice
    let undo: () -> Void
    let expire: () -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var usesVoiceOver
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        typeSize.foodRow {
            Text(notice.message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if notice.undo != nil {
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
        .contentShape(.rect(cornerRadius: SpindleRadius.card))
        .onTapGesture {}
        .padding(.horizontal, SpindleSpacing.md)
        .onChange(of: notice, initial: true) {
            AccessibilityNotification.Announcement(notice.message).post()
        }
        .task(id: notice) {
            do {
                try await Task.sleep(for: .seconds(notice == .undone ? 2 : 10))
            } catch {
                return
            }
            // Reaching the button takes longer with VoiceOver.
            if !usesVoiceOver || notice.undo == nil {
                expire()
            }
        }
    }
}
