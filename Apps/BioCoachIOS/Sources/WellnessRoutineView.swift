import BioCoachDomain
import SwiftUI

struct WellnessRoutineView: View {
    let store: WellnessRoutineStore
    @Environment(\.dismiss) var dismiss
    @State var bottleAmount = ""
    @State var customAmount = ""
    @State var supplementName = ""
    @State var supplementAmount = ""
    @State var supplementUnit = ""
    @State var scheduledTime = Date()
    @State var anchorID = ""
    @State var anchorTime = Date()
    @State var movedAnchorTime = Date()

    var body: some View {
        NavigationStack {
            Form {
                waterSection

                supplementSection

                anchorSection

                proposalSection

                pauseProposalSection

                pauseSection

                recentLogsSection

                if let status = store.status {
                    HStack {
                        Text(status)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier(AccessibilityID.wellnessStatus)
                        if store.canUndoDeletion {
                            Button("Undo") { Task { await store.undoDeletion() } }
                                .accessibilityIdentifier(AccessibilityID.wellnessUndoDeletion)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
                }
            }
            .navigationTitle("Water & Supplements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.wellnessDone)
                }
            }
            .safeAreaInset(edge: .bottom) { statusInset }
            .task { await store.refresh(); restoreSettings() }
        }
    }

    var cue: RoutineCue? {
        guard !anchorID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        do {
            return try RoutineCue(anchorID: anchorID, anchorTime: anchorTime, offsetMinutes: 0)
        } catch {
            return nil
        }
    }

    private func restoreSettings() {
        if let water = store.snapshot.waterRoutine {
            bottleAmount = String(water.bottleAmountMillilitres)
            if let cue = water.cue {
                anchorID = cue.anchorID
                anchorTime = cue.anchorTime
                movedAnchorTime = cue.anchorTime
            }
        }
        if let schedule = store.snapshot.activeSupplementSchedule {
            supplementName = schedule.name
            supplementAmount = schedule.amount
            supplementUnit = schedule.unit
            scheduledTime = Date.routineDate(minuteOfDay: schedule.scheduledMinuteOfDay)
            if let cue = schedule.cue {
                anchorID = cue.anchorID
                anchorTime = cue.anchorTime
                movedAnchorTime = cue.anchorTime
            }
        }
    }
}

extension Int {
    var formattedRoutineTime: String {
        Date.routineDate(minuteOfDay: self).formatted(date: .omitted, time: .shortened)
    }
}

extension Date {
    var routineMinuteOfDay: Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: self)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func routineDate(minuteOfDay: Int) -> Date {
        Calendar.current.startOfDay(for: Date())
            .addingTimeInterval(TimeInterval(minuteOfDay * 60))
    }
}
