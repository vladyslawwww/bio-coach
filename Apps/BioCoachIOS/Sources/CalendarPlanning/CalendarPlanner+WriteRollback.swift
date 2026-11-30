import BioCoachDomain
import BioCoachPersistence
import BioCoachSync

extension CalendarPlanner {
    func withRollback(
        _ operation: () async throws -> Void,
        rollback: @escaping () async throws -> Void
    ) async throws {
        do {
            try await operation()
        } catch {
            do {
                try await rollback()
            } catch {
                writes.repair = rollback
            }
            throw error
        }
    }
}
