import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func scheduleConditioning(goal: ConditioningGoal, starting start: Date, ending end: Date) async {
        guard goal.isApproved else {
            message = "Approve a conditioning goal before scheduling recurring sessions."
            return
        }
        guard end > start else {
            message = "Choose an availability window that ends after it starts."
            return
        }

        await write(failureMessage: "Could not schedule conditioning. Your existing plan was kept.") {
            let existing = try await repository.fetchAll()
            let weeks = 4
            var occupied = existing.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            guard !conditioningIsScheduled(existing, starting: start, weeks: weeks) else {
                return "Conditioning is already scheduled in this window."
            }
            if !selected.isEmpty {
                let busy = try await source.fetchBusyWindows(
                    calendarIds: selected,
                    startDate: start,
                    endDate: start.addingTimeInterval(TimeInterval(weeks * 7 * 86400))
                )
                occupied += busy.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            }
            let additions = makeConditioningPlans(
                goal: goal,
                starting: start,
                ending: end,
                occupied: occupied,
                weeks: weeks
            )
            try await persistNewPlans(additions)
            return conditioningScheduleSummary(additions.count)
        }
    }

    private func makeConditioningPlans(
        goal: ConditioningGoal,
        starting start: Date,
        ending end: Date,
        occupied initialOccupied: [DateInterval],
        weeks: Int
    ) -> [PlannedActivityBlock] {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: start)
        let startOffset = start.timeIntervalSince(dayStart)
        let windowDuration = end.timeIntervalSince(start)
        var additions: [PlannedActivityBlock] = []
        var occupied = initialOccupied
        for week in 0 ..< weeks {
            let availability = (0 ..< 7).compactMap { day -> DateInterval? in
                guard let date = calendar.date(byAdding: .day, value: week * 7 + day, to: dayStart) else {
                    return nil
                }
                return DateInterval(start: date.addingTimeInterval(startOffset), duration: windowDuration)
            }
            let intervals = ConditioningSchedulePlanner.schedule(
                goal: goal,
                availability: availability,
                occupied: occupied
            )
            additions += intervals.map {
                PlannedActivityBlock(
                    activityKind: .conditioning,
                    startDate: $0.start,
                    endDate: $0.end,
                    createdAt: Date()
                )
            }
            occupied += intervals
        }
        return additions
    }

    private func conditioningIsScheduled(
        _ plans: [PlannedActivityBlock],
        starting start: Date,
        weeks: Int
    ) -> Bool {
        let end = start.addingTimeInterval(TimeInterval(weeks * 7 * 86400))
        return plans.contains {
            $0.activityKind == .conditioning && $0.startDate >= start && $0.startDate < end
        }
    }

    private func conditioningScheduleSummary(_ count: Int) -> String {
        guard count > 0 else {
            return "No conditioning slots fit your availability and current plans. Nothing was changed."
        }
        return "Scheduled \(count) sessions for four weeks. These local plans are not calendar bookings."
    }
}
