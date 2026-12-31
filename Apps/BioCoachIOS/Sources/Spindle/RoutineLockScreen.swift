import ActivityKit
import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// Puts the current list on the Lock Screen as a Live Activity.
@MainActor
enum RoutineLockScreen {
    static func isAvailable(for slot: RoutineSlot) -> Bool {
        slot != .daytime && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    static func show(_ routine: DailyRoutineEvaluation, slot: RoutineSlot) async {
        for activity in Activity<RoutineActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        RoutineReminders.undoDismissal(of: slot)
        do {
            _ = try Activity<RoutineActivityAttributes>.request(
                attributes: .init(slot: slot.title),
                content: .init(
                    state: .init(routine, slot: slot),
                    staleDate: Calendar.current.dateInterval(of: .day, for: .now)?.end
                )
            )
        } catch { return }
    }
}
