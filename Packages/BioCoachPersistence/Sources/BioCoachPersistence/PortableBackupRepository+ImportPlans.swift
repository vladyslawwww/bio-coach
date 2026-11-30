import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func applyPlan(_ record: PortableBackup.Record) async throws {
        if record.id.hasPrefix("starter-week:") {
            let profileID = String(record.id.dropFirst("starter-week:".count))
            let week = try decode(record, as: StarterWeek.self)
            guard !profileID.isEmpty else { throw PortableBackupError.invalidRecord }
            try await starterWeeks.save(week, profileID: profileID)
            return
        }
        if record.id.hasPrefix("change:") {
            let change = try decode(record, as: ActivityPlanChange.self)
            guard
                record.id == "change:\(change.id.uuidString)",
                change.before.id == change.planID,
                change.before.startDate < change.before.endDate,
                change.after == nil || change.after?.id == change.planID,
                change.after.map({ $0.startDate < $0.endDate }) ?? true,
                !change.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw PortableBackupError.invalidRecord }
            let portable = ActivityPlanChange(
                id: change.id,
                planID: change.planID,
                before: portablePlan(change.before),
                after: change.after.map(portablePlan),
                reason: change.reason,
                changedAt: change.changedAt,
                undoesChangeID: change.undoesChangeID
            )
            try await plans.mergeImportedChange(portable)
            return
        }
        let imported = try decode(record, as: PlannedActivityBlock.self)
        guard imported.id.uuidString == record.id else { throw PortableBackupError.invalidRecord }
        try await plans.insert(PlannedActivityBlock(
            id: imported.id,
            activityKind: imported.activityKind,
            startDate: imported.startDate,
            endDate: imported.endDate,
            createdAt: imported.createdAt,
            customCommitmentID: imported.customCommitmentID,
            customTitle: imported.customTitle,
            customCriteria: imported.customCriteria,
            customAvailabilityStartMinute: imported.customAvailabilityStartMinute,
            customAvailabilityEndMinute: imported.customAvailabilityEndMinute
        ))
    }
}
