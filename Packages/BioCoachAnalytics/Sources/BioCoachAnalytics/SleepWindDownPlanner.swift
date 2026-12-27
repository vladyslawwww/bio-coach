public import BioCoachDomain
public import Foundation

/// A wind-down priority decision and any flexible calendar blocks moved to protect it.
public struct SleepWindDownPlan: Equatable, Sendable {
    public let prioritizesWindDown: Bool
    public let rescheduledActivities: [PlannedActivityBlock]
    public let preservedActivities: [PlannedActivityBlock]

    public init(
        prioritizesWindDown: Bool,
        rescheduledActivities: [PlannedActivityBlock],
        preservedActivities: [PlannedActivityBlock]
    ) {
        self.prioritizesWindDown = prioritizesWindDown
        self.rescheduledActivities = rescheduledActivities
        self.preservedActivities = preservedActivities
    }
}

/// Protects a configured wind-down after short sleep while keeping prescribed training intact.
public struct SleepWindDownPlanner: Sendable {
    public static let defaultSleepGoalHours = 7.5
    public let sleepGoalHours: Double

    public init(sleepGoalHours: Double = Self.defaultSleepGoalHours) {
        self.sleepGoalHours = max(0, sleepGoalHours)
    }

    public func plan(
        sleep: SleepRecord?,
        windDown: DateInterval,
        activities: [PlannedActivityBlock],
        busy: [DateInterval] = []
    ) -> SleepWindDownPlan? {
        guard let sleep, sleep.durationHours < sleepGoalHours else { return nil }

        let conflicting = activities.filter { activity in
            isFlexible(activity) && activity.startDate < windDown.end && activity.endDate > windDown.start
        }
        var occupied = activities.filter { activity in
            !conflicting.contains(where: { $0.id == activity.id })
        }.map { DateInterval(start: $0.startDate, end: $0.endDate) } + busy
        var moved: [PlannedActivityBlock] = []
        let available = DateInterval(
            start: windDown.start.addingTimeInterval(-12 * 3600),
            end: windDown.start
        )

        for activity in conflicting.sorted(by: { $0.startDate < $1.startDate }) {
            let duration = activity.endDate.timeIntervalSince(activity.startDate)
            guard let slot = CalendarSlotFinder().find(
                in: available,
                busy: occupied,
                duration: duration,
                buffer: 0
            ), slot.duration == duration else { return nil }
            let updated = PlannedActivityBlock(
                id: activity.id,
                activityKind: activity.activityKind,
                startDate: slot.start,
                endDate: slot.end,
                calendarEventId: activity.calendarEventId,
                targetCalendarId: activity.targetCalendarId,
                reservationKey: activity.reservationKey,
                createdAt: activity.createdAt
            )
            moved.append(updated)
            occupied.append(slot)
        }

        let training = activities
            .filter { $0.activityKind == .gym || $0.activityKind == .minimumViableSession }
        return SleepWindDownPlan(
            prioritizesWindDown: true,
            rescheduledActivities: moved,
            preservedActivities: training
        )
    }

    private func isFlexible(_ activity: PlannedActivityBlock) -> Bool {
        activity.activityKind == .walk || activity.activityKind == .standingBreak ||
            activity.activityKind == .conditioning
    }
}
