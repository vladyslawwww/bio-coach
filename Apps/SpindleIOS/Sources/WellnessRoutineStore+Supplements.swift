import Foundation
import SpindleDomain

extension WellnessRoutineStore {
    func takenSupplementIDs(on date: Date = Date(), calendar: Calendar = .current) -> Set<UUID> {
        Set(
            snapshot.supplementLogs
                .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
                .map(\.scheduleID)
        )
    }

    @discardableResult
    func saveSupplement(_ schedule: SupplementSchedule) async -> Bool {
        await change(
            failure: "Could not save supplement.",
            success: { _ in "Saved \(schedule.name)." },
            { $0.saveSupplement(schedule) }
        ) != nil
    }

    @discardableResult
    func deleteSupplement(id: UUID) async -> Bool {
        await change(
            failure: "Could not remove supplement.",
            success: { _ in "Removed supplement." },
            { $0.removeSupplement(id: id) }
        ) != nil
    }

    @discardableResult
    func logSupplement(id: UUID, at date: Date = Date()) async -> SupplementIntakeLog? {
        await change(
            failure: "Could not log supplement.",
            success: { "Logged \($0.scheduleName)." },
            { try $0.logSupplement(id: id, at: date) }
        )
    }

    /// Logs a supplement by name, adding it to the stack first if it is new.
    @discardableResult
    func logSupplement(named name: String?, at date: Date) async -> SupplementIntakeLog? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return await change(
            failure: trimmed.isEmpty
                ? "No supplement saved yet. Tell Coach what you take."
                : "Could not log supplement.",
            success: { "Logged \($0.scheduleName)." },
            { snapshot in
                let known = trimmed.isEmpty ? snapshot.supplements.first : snapshot.supplements.first {
                    $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
                }
                let schedule = try known ?? SupplementSchedule(
                    name: trimmed, amount: "1", unit: "serving", scheduledMinuteOfDay: 480
                )
                snapshot.saveSupplement(schedule)
                return try snapshot.logSupplement(id: schedule.id, at: date)
            }
        )
    }

    @discardableResult
    func logDueSupplements(
        in slots: Set<SupplementTimingSlot> = Set(SupplementTimingSlot.allCases),
        at date: Date = Date(),
        calendar: Calendar = .current
    ) async -> [SupplementIntakeLog]? {
        await change(
            failure: "Could not log supplements.",
            success: {
                $0.isEmpty
                    ? "Those supplements are already taken today."
                    : "Logged \($0.count) supplement\($0.count == 1 ? "" : "s")."
            },
            { try $0.logDueSupplements(in: slots, on: date, calendar: calendar) }
        )
    }

    @discardableResult
    func deleteSupplementLog(id: UUID) async -> Bool {
        await change(
            failure: "Could not delete this supplement log.",
            success: { _ in "Supplement log deleted." },
            { $0.supplementLogs.removeAll { $0.id == id } }
        ) != nil
    }
}
