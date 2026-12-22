public import BioCoachDomain

public extension ActivityPlanRepository {
    /// Adds or updates one portable change record without rewriting the current plan state.
    func mergeImportedChange(_ change: ActivityPlanChange) throws {
        let archive = try read()
        let changes = (archive.changes.filter { $0.id != change.id } + [change])
            .sorted { ($0.changedAt, $0.id.uuidString) < ($1.changedAt, $1.id.uuidString) }
        try write(archive.plans, changes: changes, matches: archive.matches)
    }

    /// Replaces plans that overlap the selected imported plan in one atomic archive write.
    func replaceOverlapping(with plan: PlannedActivityBlock) throws {
        guard plan.startDate < plan.endDate else { throw ActivityPlanConflict.invalidDuration }
        let archive = try read()
        let retained = archive.plans.filter { current in
            current.id == plan.id || current.startDate >= plan.endDate || current.endDate <= plan.startDate
        }
        let updated = retained.filter { $0.id != plan.id } + [plan]
        try write(
            updated.sorted { $0.startDate < $1.startDate },
            changes: archive.changes,
            matches: archive.matches
        )
    }
}
