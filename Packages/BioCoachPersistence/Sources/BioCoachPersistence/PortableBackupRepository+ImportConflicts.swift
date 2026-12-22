import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func overlappingPlanConflicts(
        in records: [PortableBackup.Record],
        localRecords: [String: PortableBackup.Record],
        excluding resolvedIDs: Set<String>
    ) async throws -> [PortableBackup.Conflict] {
        let savedPlans = try await plans.fetchAll()
        var conflicts: [PortableBackup.Conflict] = []
        for imported in records where
            imported.category == .plans &&
            !imported.id.hasPrefix("starter-week:") &&
            !imported.id.hasPrefix("change:") &&
            !resolvedIDs.contains(imported.id)
        {
            let plan = try decode(imported, as: PlannedActivityBlock.self)
            guard let overlapping = savedPlans.first(where: {
                $0.id != plan.id && $0.startDate < plan.endDate && $0.endDate > plan.startDate
            }), let local = localRecords["plans:\(overlapping.id.uuidString)"] else { continue }
            conflicts.append(PortableBackup.Conflict(local: local, imported: imported))
        }
        return conflicts
    }

    func replaceOverlappingPlans(with record: PortableBackup.Record) async throws {
        let imported = try decode(record, as: PlannedActivityBlock.self)
        guard imported.id.uuidString == record.id else { throw PortableBackupError.invalidRecord }
        try await plans.replaceOverlapping(with: portablePlan(imported))
    }
}
