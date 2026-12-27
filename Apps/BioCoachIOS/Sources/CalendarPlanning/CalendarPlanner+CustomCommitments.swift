import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import Foundation

private struct CustomCommitmentScheduleRequest {
    let id: UUID
    let title: String
    let criteria: String
    let weeklyFrequency: Int
    let availability: DateInterval
}

extension CalendarPlanner {
    func scheduleCustomCommitment(
        title: String,
        criteria: String,
        weeklyFrequency: Int,
        availability: DateInterval
    ) async {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCriteria = criteria.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanCriteria.isEmpty, (1 ... 7).contains(weeklyFrequency) else {
            message = "Add a name, clear completion criteria, and a weekly frequency from 1 to 7."
            return
        }
        guard availability.duration >= 1800 else {
            message = "Choose at least a 30-minute availability window."
            return
        }
        await write(failureMessage: "Could not save the custom commitment.") {
            let existing = try await repository.fetchAll()
            let plans = Self.customCommitmentPlans(
                request: CustomCommitmentScheduleRequest(
                    id: UUID(),
                    title: cleanTitle,
                    criteria: cleanCriteria,
                    weeklyFrequency: weeklyFrequency,
                    availability: availability
                ),
                existing: existing
            )
            guard !plans.isEmpty else {
                return "No occurrence fit the agreed availability. Your plan was not changed."
            }
            try await persistNewPlans(plans)
            return "Saved \(plans.count) occurrences for the next four weeks. You can reschedule each one."
        }
    }

    func updateFutureCustomCommitment(id: UUID, title: String, criteria: String) async {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCriteria = criteria.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanCriteria.isEmpty else {
            message = "Add a name and completion criteria before updating future occurrences."
            return
        }
        await write(failureMessage: "Could not update future occurrences.") {
            let now = Date()
            let currentPlans = try await repository.fetchAll()
            let future = currentPlans.filter { $0.customCommitmentID == id && $0.startDate >= now }
            for before in future {
                let after = PlannedActivityBlock(
                    id: before.id,
                    activityKind: .custom,
                    startDate: before.startDate,
                    endDate: before.endDate,
                    calendarEventId: before.calendarEventId,
                    targetCalendarId: before.targetCalendarId,
                    reservationKey: before.reservationKey,
                    createdAt: before.createdAt,
                    customCommitmentID: id,
                    customTitle: cleanTitle,
                    customCriteria: cleanCriteria,
                    customAvailabilityStartMinute: before.customAvailabilityStartMinute,
                    customAvailabilityEndMinute: before.customAvailabilityEndMinute
                )
                let change = ActivityPlanChange(
                    planID: before.id,
                    before: before,
                    after: after,
                    reason: "Updated custom commitment prospectively.",
                    changedAt: now
                )
                _ = try await repository.apply(change)
            }
            return future.isEmpty
                ? "No future occurrences remain to update."
                : "Updated \(future.count) future occurrences. Earlier reviews stay unchanged."
        }
    }

    private static func customCommitmentPlans(
        request: CustomCommitmentScheduleRequest,
        existing: [PlannedActivityBlock]
    ) -> [PlannedActivityBlock] {
        let calendar = Calendar.current
        let firstDay = calendar.startOfDay(for: request.availability.start)
        let startTime = calendar.dateComponents([.hour, .minute], from: request.availability.start)
        let endTime = calendar.dateComponents([.hour, .minute], from: request.availability.end)
        let availabilityStartMinute = (startTime.hour ?? 0) * 60 + (startTime.minute ?? 0)
        let availabilityEndMinute = (endTime.hour ?? 0) * 60 + (endTime.minute ?? 0)
        var occupied = existing.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        var plans: [PlannedActivityBlock] = []
        for week in 0 ..< 4 {
            for session in 0 ..< request.weeklyFrequency {
                let offset = week * 7 + session * 7 / request.weeklyFrequency
                guard
                    let day = calendar.date(byAdding: .day, value: offset, to: firstDay),
                    let window = dailyAvailability(
                        on: day,
                        start: startTime,
                        end: endTime,
                        calendar: calendar
                    ),
                    let slot = CalendarSlotFinder().find(
                        in: window,
                        busy: occupied,
                        duration: 1800,
                        buffer: 0
                    )
                else { continue }
                let plan = PlannedActivityBlock(
                    activityKind: .custom,
                    startDate: slot.start,
                    endDate: slot.end,
                    createdAt: Date(),
                    customCommitmentID: request.id,
                    customTitle: request.title,
                    customCriteria: request.criteria,
                    customAvailabilityStartMinute: availabilityStartMinute,
                    customAvailabilityEndMinute: availabilityEndMinute
                )
                plans.append(plan)
                occupied.append(slot)
            }
        }
        return plans
    }

    private static func dailyAvailability(
        on day: Date,
        start: DateComponents,
        end: DateComponents,
        calendar: Calendar
    ) -> DateInterval? {
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = start.hour
        components.minute = start.minute
        guard let startDate = calendar.date(from: components) else { return nil }
        components.hour = end.hour
        components.minute = end.minute
        guard let endDate = calendar.date(from: components), endDate > startDate else { return nil }
        return DateInterval(start: startDate, end: endDate)
    }
}
