import BioCoachDomain

extension CalendarPlanner {
    func replace(_ before: PlannedActivityBlock, with after: PlannedActivityBlock) async throws {
        try await requireCurrent(before)
        try await repository.insert(after)
        if after.calendarEventId != nil {
            try await withRollback {
                try await source.updateOwnedEvent(for: after)
            } rollback: { [repository] in
                try await repository.insert(before)
            }
        }
    }

    func restore(_ plan: PlannedActivityBlock) async throws {
        guard try await repository.fetchAll().allSatisfy({ $0.id != plan.id }) else {
            throw WriteError.stalePlan
        }
        guard plan.calendarEventId != nil, let calendarId = plan.targetCalendarId else {
            try await repository.insert(plan)
            return
        }
        let restored = try await createLinkedPlan(plan, in: calendarId)
        for (index, action) in undoHistory.enumerated() {
            guard case let .edit(before, after) = action, after.id == restored.id else { continue }
            undoHistory[index] = .edit(
                before: before.withCalendarLink(eventId: restored.calendarEventId, calendarId: calendarId),
                after: after.withCalendarLink(eventId: restored.calendarEventId, calendarId: calendarId)
            )
        }
    }

    func exportNewPlan(_ plan: PlannedActivityBlock, to calendarId: String) async -> String {
        do {
            _ = try await createLinkedPlan(plan, in: calendarId)
            return "Saved and added to your selected calendar."
        } catch {
            return "Saved locally. Could not add the calendar event."
        }
    }

    private func createLinkedPlan(
        _ plan: PlannedActivityBlock,
        in calendarId: String
    ) async throws -> PlannedActivityBlock {
        let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: calendarId)
        let linked = plan.withCalendarLink(eventId: eventId, calendarId: calendarId)
        try await withRollback {
            try await repository.insert(linked)
        } rollback: { [source] in
            try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
        }
        return linked
    }
}
