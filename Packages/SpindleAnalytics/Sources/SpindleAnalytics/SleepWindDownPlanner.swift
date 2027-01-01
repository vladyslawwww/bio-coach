public import Foundation
public import SpindleDomain

/// Clears a wind-down by moving flexible plans earlier. Gym sessions always stay where they are.
public enum SleepWindDownPlanner {
    /// The part of the day flexible plans may move to, ending where the wind-down starts.
    public static func searchWindow(before windDown: DateInterval, now: Date) -> DateInterval {
        let start = max(now, windDown.start.addingTimeInterval(-12 * 3600))
        return DateInterval(start: min(start, windDown.start), end: windDown.start)
    }

    /// The moved plans, or nil when one of them has nowhere to go.
    public static func plan(
        windDown: DateInterval,
        activities: [PlannedActivityBlock],
        busy: [DateInterval],
        now: Date
    ) -> [PlannedActivityBlock]? {
        let conflicting = activities.filter {
            $0.activityKind != .gym && $0.endDate > now
                && $0.startDate < windDown.end && $0.endDate > windDown.start
        }
        let movedIDs = Set(conflicting.map(\.id))
        var occupied = busy + activities.filter { !movedIDs.contains($0.id) }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
        let available = searchWindow(before: windDown, now: now)
        var moved: [PlannedActivityBlock] = []
        for activity in conflicting.sorted(by: { $0.startDate < $1.startDate }) {
            let duration = activity.endDate.timeIntervalSince(activity.startDate)
            guard
                let slot = CalendarSlotFinder().find(
                    in: available,
                    busy: occupied,
                    duration: duration,
                    buffer: 0
                ),
                slot.duration == duration
            else { return nil }
            moved.append(activity.scheduled(from: slot.start, to: slot.end))
            occupied.append(slot)
        }
        return moved
    }
}
