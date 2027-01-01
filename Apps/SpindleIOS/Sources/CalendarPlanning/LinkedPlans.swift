import Foundation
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

    func remove(id: UUID) async throws -> PlannedActivityBlock? {
        guard let plan = try await plans.fetchAll().first(where: { $0.id == id }) else { return nil }
        try await plans.delete(id: id)
        guard let eventId = plan.calendarEventId else { return plan }
        do {
            try await calendar.deleteOwnedEvent(eventId: eventId, planId: id)
        } catch CalendarSyncError.unownedEvent {
            // The user already deleted the event, or made it their own.
            return plan
        } catch {
            try await plans.insert(plan)
            throw error
        }
        return plan
    }

    func link(_ plan: PlannedActivityBlock, to calendarId: String) async throws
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

    /// Changes the event, or makes a new one when the user deleted it.
    func updateEvent(for plan: PlannedActivityBlock) async throws {
        do {
            try await calendar.updateOwnedEvent(for: plan)
        } catch CalendarSyncError.unownedEvent {
            guard let calendarId = plan.targetCalendarId else { throw CalendarSyncError.unownedEvent }
            _ = try await link(plan, to: calendarId)
        }
    }
}
