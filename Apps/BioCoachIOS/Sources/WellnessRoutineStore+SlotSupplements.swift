import BioCoachDomain
import Foundation

extension WellnessRoutineStore {
    @discardableResult
    func logDueSupplements(
        for slots: Set<SupplementTimingSlot>,
        at date: Date = Date(),
        calendar: Calendar = .current
    ) async -> [SupplementIntakeLog]? {
        do {
            let created = try await repository.logDueSupplements(
                for: slots,
                on: date,
                calendar: calendar
            )
            await refresh()
            if created.isEmpty {
                status = "All supplements in this window are already taken today."
            } else {
                status = "Logged \(created.count) supplement\(created.count == 1 ? "" : "s")."
            }
            return created
        } catch {
            await refresh()
            status = "Could not log supplements."
            return nil
        }
    }
}
