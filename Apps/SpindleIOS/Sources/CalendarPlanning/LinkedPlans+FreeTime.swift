import Foundation
import SpindleAnalytics
import SpindleDomain

extension LinkedPlans {
    /// Books a walk and a standing break in free time between two hours.
    func addMovementBreaks(in hours: DateInterval, now: Date) async throws -> [PlannedActivityBlock] {
        guard
            let breaks = try await MovementBreakScheduler.schedule(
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
        let previous = moved.compactMap { plan in saved.first { $0.id == plan.id } }
        try await replace(previous, with: moved)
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
