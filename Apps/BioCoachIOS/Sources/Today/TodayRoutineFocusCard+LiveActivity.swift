import ActivityKit
import BioCoachDomain
import SwiftUI

extension TodayRoutineFocusCard {
    private var routineActivityState: RoutineActivityAttributes.ContentState {
        .init(evaluation, slot: selectedSlot)
    }

    @ViewBuilder
    var liveActivityButton: some View {
        if selectedSlot != .daytime, !dueItems.isEmpty, ActivityAuthorizationInfo().areActivitiesEnabled {
            Button("Show on Lock Screen", systemImage: "lock") {
                Task { await startRoutineActivity() }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func startRoutineActivity() async {
        for activity in Activity<RoutineActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        RoutineReminders.undoDismissal(of: selectedSlot)
        do {
            _ = try Activity<RoutineActivityAttributes>.request(
                attributes: .init(slot: selectedSlot.title),
                content: .init(
                    state: routineActivityState,
                    staleDate: Calendar.current.startOfDay(for: .now)
                        .addingTimeInterval(86400)
                )
            )
        } catch { return }
    }
}
