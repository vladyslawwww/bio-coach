import SpindleDomain
import SpindlePersistence
import SpindleSync

extension CalendarPlanner {
    func persistNewPlans(_ plans: [PlannedActivityBlock]) async throws {
        try await withRollback {
            for plan in plans {
                try await repository.insert(plan)
            }
        } rollback: { [repository] in
            for plan in plans {
                try await repository.delete(id: plan.id)
            }
        }
    }
}
