import BioCoachDomain
import BioCoachPersistence
import BioCoachSync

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

    enum WriteError: Error {
        case stalePlan
    }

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

    func write(
        failureMessage: String,
        repairing: Bool = false,
        _ operation: () async throws -> String
    ) async {
        guard !writes.inProgress else { return }
        guard repairing || !needsRepair else {
            message = "Repair the last calendar change before trying again."
            return
        }
        startWrite()
        defer { endWrite() }

        let result: String
        do {
            result = try await operation()
        } catch ActivityPlanConflict.overlapsExistingPlan {
            result = "That time is occupied. Choose another slot or remove the conflicting plan."
        } catch WriteError.stalePlan {
            result = "This plan changed. Review the current plans and try again."
        } catch CalendarSyncError.permissionDenied {
            result = "\(failureMessage) Check calendar access and try again."
        } catch {
            result = failureMessage
        }
        do {
            try await reloadPlans()
            message = result
        } catch {
            message = "\(result) Could not reload plans."
        }
        if needsRepair {
            message = "The last change needs repair. Tap Retry repair."
        }
    }
}
