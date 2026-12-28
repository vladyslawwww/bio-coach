import BioCoachDomain
import SwiftUI

struct ActivityPlanChangeSummary: View {
    let changes: [ActivityPlanChange]
    let canUndoLatest: Bool
    let onUndo: (ActivityPlanChange) -> Void

    private var latest: ActivityPlanChange? {
        changes.last
    }

    var body: some View {
        if let latest {
            VStack(alignment: .leading, spacing: 8) {
                Text(latest.after == nil ? "Rest chosen" : latest.after?.startDate.formatted(
                    date: .abbreviated,
                    time: .shortened
                ) ?? "Plan updated")
                    .font(.headline)
                Text(latest.reason)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.planChangeReason)
                if canUndoLatest {
                    Button("Undo plan change") { onUndo(latest) }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AccessibilityID.planChangeUndo)
                }
                if changes.count > 1 {
                    DisclosureGroup("Earlier plan changes") {
                        ForEach(Array(changes.dropLast().reversed())) { change in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(change.changedAt, format: .dateTime)
                                    .font(.subheadline.weight(.semibold))
                                Text(change.reason)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.planChangeEarlier)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
