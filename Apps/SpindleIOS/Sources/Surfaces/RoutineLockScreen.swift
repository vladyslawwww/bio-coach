import ActivityKit
import Foundation
import SpindleDomain

/// Keeps what is left in this part of the day on the Lock Screen and in the Dynamic Island.
@MainActor
enum RoutineLockScreen {
    static func isAvailable(for slot: RoutineSlot) -> Bool {
        slot != .daytime && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// The day ends at midnight, and so does its list.
    static func show(_ slot: RoutineSlot, finished: Int, glance: TodayGlance) async {
        await end()
        RoutineReminders.undoDismissal(of: slot)
        do {
            _ = try Activity<RoutineActivity>.request(
                attributes: .init(slot: slot, dayID: glance.dayID),
                content: .init(
                    state: .init(finished: finished, steps: glance.steps.filter { $0.slot == slot }),
                    staleDate: Calendar.current.dateInterval(of: .day, for: .now)?.end
                )
            )
        } catch { return }
    }

    /// Follows the day, whichever screen, widget or Coach tool changed it.
    static func update(from glance: TodayGlance) async {
        for activity in Activity<RoutineActivity>.activities {
            let previous = activity.content.state
            let steps = glance.steps.filter { $0.slot == activity.attributes.slot }
            guard activity.attributes.dayID == glance.dayID, !steps.isEmpty else {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            guard steps != previous.steps else { continue }
            let total = previous.finished + previous.steps.count
            await activity.update(.init(
                state: .init(finished: max(0, total - steps.count), steps: steps),
                staleDate: activity.content.staleDate
            ))
        }
    }

    /// Hides the list and today's reminder for that part of the day.
    static func hide(at date: Date, calendar: Calendar) async {
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
        for activity in Activity<RoutineActivity>.activities where activity.attributes.dayID == dayID {
            RoutineReminders.dismiss(activity.attributes.slot, on: date, calendar: calendar)
        }
        await end()
    }

    static func end() async {
        for activity in Activity<RoutineActivity>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
