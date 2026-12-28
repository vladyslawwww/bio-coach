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

    public static func nextWindDownInterval(
        for sleep: SleepRecord,
        referenceDate: Date,
        calendar: Calendar = .current
    ) -> DateInterval {
        let dayStart = calendar.startOfDay(for: referenceDate)
        let targetHour = sleep.bedtimeHour24 >= 24 ? 22.5 : sleep.bedtimeHour24
        let totalMinutes = max(0, Int((targetHour * 60).rounded()))
        let extraDays = totalMinutes / 1440
        let minuteOfDay = totalMinutes % 1440
        let wholeHour = minuteOfDay / 60
        let minutes = minuteOfDay % 60
        let baseDay = extraDays == 0
            ? dayStart
            : (calendar.date(byAdding: .day, value: extraDays, to: dayStart) ?? dayStart)
        var start = calendar.date(
            bySettingHour: wholeHour,
            minute: minutes,
            second: 0,
            of: baseDay
        ) ?? baseDay.addingTimeInterval(Double(minuteOfDay) * 60)
        if start <= referenceDate {
            let nextDay = calendar.date(byAdding: .day, value: 1, to: baseDay)
                ?? baseDay.addingTimeInterval(86400)
            start = calendar.date(
                bySettingHour: wholeHour,
                minute: minutes,
                second: 0,
                of: nextDay
            ) ?? nextDay.addingTimeInterval(Double(minuteOfDay) * 60)
        }
        return DateInterval(start: start, duration: 1800)
    }

    public func plan(
        sleep: SleepRecord?,
        windDown: DateInterval,
        activities: [PlannedActivityBlock],
        busy: [DateInterval] = [],
        earliestStart: Date? = nil
    ) -> SleepWindDownPlan? {
        guard let sleep, sleep.durationHours < sleepGoalHours else { return nil }

        let conflicting = activities.filter { activity in
            isFlexible(activity) && activity.startDate < windDown.end && activity.endDate > windDown.start
        }
        var occupied = activities.filter { activity in
            !conflicting.contains(where: { $0.id == activity.id })
        }.map { DateInterval(start: $0.startDate, end: $0.endDate) } + busy
        var moved: [PlannedActivityBlock] = []
        let lookbackStart = windDown.start.addingTimeInterval(-12 * 3600)
        let windowStart = earliestStart.map { max($0, lookbackStart) } ?? lookbackStart
        guard windowStart < windDown.start else { return nil }
        let available = DateInterval(start: windowStart, end: windDown.start)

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
