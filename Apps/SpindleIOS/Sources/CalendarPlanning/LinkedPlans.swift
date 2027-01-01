import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import SpindleSync

/// Saved plans and the calendar events Spindle made for them, always changed together.
@MainActor
struct LinkedPlans {
    typealias Source = CalendarDataSourceProtocol & CalendarEventWriterProtocol

    enum PlanError: Error {
        case noRoom
    }

    let plans: ActivityPlanRepository
    let calendar: any Source

    /// Saves a plan, and puts it in the first writable calendar when access is on.
    func add(_ plan: PlannedActivityBlock) async throws -> PlannedActivityBlock {
        try await plans.insert(plan)
        do {
            guard
                await calendar.permissionStatus() == .authorized,
                let target = try await calendar.fetchCalendars().first(where: \.allowsContentModifications)
            else { return plan }
            return try await link(plan, to: target.id)
        } catch {
            try await plans.delete(id: plan.id)
            throw error
        }
    }

    /// Saves the new version of a plan, keeping the old one when its calendar event cannot follow.
    func replace(_ previous: PlannedActivityBlock, with plan: PlannedActivityBlock) async throws {
        try await plans.insert(plan)
        guard plan.calendarEventId != nil else { return }
        do {
            try await calendar.updateOwnedEvent(for: plan)
        } catch {
            try await plans.insert(previous)
            throw error
        }
    }

    func remove(id: UUID) async throws -> PlannedActivityBlock? {
        guard let plan = try await plans.fetchAll().first(where: { $0.id == id }) else { return nil }
        try await plans.delete(id: id)
        guard let eventId = plan.calendarEventId else { return plan }
        do {
            try await calendar.deleteOwnedEvent(eventId: eventId, planId: id)
        } catch {
            try await plans.insert(plan)
            throw error
        }
        return plan
    }

    /// Puts an earlier version back, whether the plan was moved or deleted since.
    func restore(_ plan: PlannedActivityBlock) async throws {
        if let current = try await plans.fetchAll().first(where: { $0.id == plan.id }) {
            try await replace(current, with: plan.withCalendarLink(
                eventId: current.calendarEventId,
                calendarId: current.targetCalendarId
            ))
        } else if plan.calendarEventId != nil, let calendarId = plan.targetCalendarId {
            _ = try await link(plan, to: calendarId)
        } else {
            try await plans.insert(plan)
        }
    }

    private func link(_ plan: PlannedActivityBlock, to calendarId: String) async throws
        -> PlannedActivityBlock
    {
        let eventId = try await calendar.saveOwnedEvent(for: plan, inCalendarId: calendarId)
        let linked = plan.withCalendarLink(eventId: eventId, calendarId: calendarId)
        do {
            try await plans.insert(linked)
            return linked
        } catch {
            try await calendar.deleteOwnedEvent(eventId: eventId, planId: plan.id)
            throw error
        }
    }
}

extension LinkedPlans {
    /// Follows upcoming workouts the user moved or deleted in their calendar app.
    func followCalendarChanges(now: Date) async throws {
        guard await calendar.permissionStatus() == .authorized else { return }
        for plan in try await plans.fetchAll() where plan.endDate > now {
            guard let eventId = plan.calendarEventId, let calendarId = plan.targetCalendarId else { continue }
            let event = try await calendar.fetchLinkedEvent(
                eventId: eventId,
                calendarId: calendarId,
                planID: plan.id,
                planStartDate: plan.startDate,
                planEndDate: plan.endDate
            )
            switch event {
            case .explicitlyDeleted:
                try await plans.delete(id: plan.id)
            case let .located(window, newEventId, newCalendarId):
                let current = plan
                    .scheduled(from: window.startDate, to: window.endDate)
                    .withCalendarLink(eventId: newEventId, calendarId: newCalendarId)
                if current != plan {
                    try await plans.insert(current)
                }
            case .notFoundOnAccessibleCalendar, .calendarUnavailable, .indeterminate:
                continue
            }
        }
    }

    /// Books a walk and a standing break in free time between two hours.
    func addMovementBreaks(in hours: DateInterval, now: Date) async throws -> [PlannedActivityBlock] {
        guard
            let breaks = try await MovementBreakScheduler().schedule(
                in: hours,
                busy: busyTimes(in: hours)
            )
        else { throw PlanError.noRoom }
        let walk = try await add(PlannedActivityBlock(
            activityKind: .walk,
            startDate: breaks.walk.start,
            endDate: breaks.walk.end,
            createdAt: now
        ))
        do {
            return try await [walk, add(PlannedActivityBlock(
                activityKind: .standingBreak,
                startDate: breaks.standing.start,
                endDate: breaks.standing.end,
                createdAt: now
            ))]
        } catch {
            _ = try await remove(id: walk.id)
            throw error
        }
    }

    /// Moves walks, breaks and conditioning out of the wind-down. Returns each moved plan as it was before.
    func protectWindDown(_ windDown: DateInterval, now: Date) async throws -> [PlannedActivityBlock] {
        let saved = try await plans.fetchAll()
        let search = SleepWindDownPlanner.searchWindow(before: windDown, now: now)
        guard
            let moved = try await SleepWindDownPlanner.plan(
                windDown: windDown,
                activities: saved,
                busy: externalBusyTimes(in: search, plans: saved),
                now: now
            )
        else { throw PlanError.noRoom }
        var previous: [PlannedActivityBlock] = []
        do {
            for plan in moved {
                guard let before = saved.first(where: { $0.id == plan.id }) else { continue }
                try await replace(before, with: plan)
                previous.append(before)
            }
        } catch {
            for plan in previous {
                try await restore(plan)
            }
            throw error
        }
        return previous
    }

    private func busyTimes(in window: DateInterval) async throws -> [DateInterval] {
        let saved = try await plans.fetchAll()
        return try await externalBusyTimes(in: window, plans: saved)
            + saved.map { DateInterval(start: $0.startDate, end: $0.endDate) }
    }

    private func externalBusyTimes(
        in window: DateInterval,
        plans: [PlannedActivityBlock]
    ) async throws -> [DateInterval] {
        guard await calendar.permissionStatus() == .authorized else { return [] }
        let owned = Set(plans.compactMap(\.calendarEventId))
        return try await calendar.fetchBusyWindows(
            calendarIds: Set(calendar.fetchCalendars().map(\.id)),
            startDate: window.start,
            endDate: window.end
        )
        .filter { !$0.isAllDay && !owned.contains($0.id) }
        .map { DateInterval(start: $0.startDate, end: $0.endDate) }
    }
}
