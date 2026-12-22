import BioCoachDomain
import SwiftUI

extension WellnessRoutineView {
    var recentLogsSection: some View {
        Section("Recent logs") {
            ForEach(store.snapshot.waterLogs.suffix(5).reversed()) { log in
                LabeledContent(
                    "Water · \(log.entryKind == .configuredBottle ? "bottle" : "custom")",
                    value: "\(log.amountMillilitres) mL · " +
                        log.loggedAt.formatted(date: .omitted, time: .shortened)
                )
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        Task { await store.deleteWaterLog(log) }
                    }
                    .accessibilityIdentifier(AccessibilityID.wellnessDeleteWaterLog)
                }
            }
            ForEach(store.snapshot.supplementLogs.suffix(5).reversed()) { log in
                LabeledContent(
                    log.scheduleName,
                    value: "\(log.amount) \(log.unit) · " +
                        log.loggedAt.formatted(date: .omitted, time: .shortened)
                )
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        Task { await store.deleteSupplementLog(log) }
                    }
                    .accessibilityIdentifier(AccessibilityID.wellnessDeleteSupplementLog)
                }
            }
        }
    }
}
