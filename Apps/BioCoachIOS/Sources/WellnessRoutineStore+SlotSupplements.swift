import BioCoachDomain
import Foundation

extension WellnessRoutineStore {
    @discardableResult
    func logDueSupplements(
        for slots: Set<SupplementTimingSlot>,
        at date: Date = Date(),
        calendar: Calendar = .current
    ) async -> [SupplementIntakeLog]? {
        let takenIDs = todayTakenSupplementIDs(on: date, calendar: calendar)
        let due = snapshot.allSupplements.filter {
            slots.contains($0.timingSlot) && !takenIDs.contains($0.id)
        }
        guard !due.isEmpty else {
            status = "All supplements in this window are already taken today."
            return []
        }
        var created: [SupplementIntakeLog] = []
        do {
            for item in due {
                let log = try await repository.logScheduledSupplement(id: item.id, at: date)
                created.append(log)
            }
            await refresh()
            status = "Logged \(created.count) supplement\(created.count == 1 ? "" : "s")."
            return created
        } catch {
            await refresh()
            status = "Could not log supplements."
            return nil
        }
    }
}
