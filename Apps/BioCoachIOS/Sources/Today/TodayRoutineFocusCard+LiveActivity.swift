import ActivityKit
import BioCoachDomain
import SwiftUI

extension TodayRoutineFocusCard {
    var routineActivityState: RoutineActivityAttributes.ContentState {
        .init(completed: finishedItems.count, pendingIDs: dueItems.map(\.id))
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

    func updateRoutineActivity() async {
        for activity in Activity<RoutineActivityAttributes>.activities
            where activity.attributes.slot == selectedSlot.title
        {
            let state = routineActivityState
            if state.remaining == 0 {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else {
                await activity.update(.init(state: state, staleDate: activity.content.staleDate))
            }
        }
    }

    private func startRoutineActivity() async {
        for activity in Activity<RoutineActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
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
