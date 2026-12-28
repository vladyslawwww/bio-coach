import BioCoachDomain
import Foundation

public extension PortableBackupRepository {
    func merge(_ backup: PortableBackup) async throws -> [PortableBackup.Conflict] {
        let local = try await exportBackup(includeProgressPhotos: true, includeExercisePhotos: true)
        let merged = try backup.merging(into: local.records)
        let localByID = Dictionary(uniqueKeysWithValues: local.records.map { (Self.key($0), $0) })
        let importedByID = Dictionary(uniqueKeysWithValues: backup.records.map { (Self.key($0), $0) })
        let planConflicts = try await overlappingPlanConflicts(
            in: backup.records,
            localRecords: localByID,
            excluding: Set(merged.conflicts.map(\.imported.id))
        )
        let overlappingIDs = Set(planConflicts.map(\.imported.id))
        for selected in merged.records.sorted(by: Self.importOrder)
            where localByID[Self.key(selected)] != selected
        {
            guard
                !overlappingIDs.contains(selected.id) || selected.category != .plans,
                importedByID[Self.key(selected)] != nil else { continue }
            try await apply(selected)
        }
        return merged.conflicts + planConflicts
    }

    func useImportedVersion(of record: PortableBackup.Record) async throws {
        if
            record.category == .plans,
            !record.id.hasPrefix("starter-week:"),
            !record.id.hasPrefix("change:")
        {
            try await replaceOverlappingPlans(with: record)
            return
        }
        try await apply(record)
    }

    internal func apply(_ record: PortableBackup.Record) async throws {
        switch record.category {
        case .profile: try await applyProfile(record)
        case .settings: try await applySetting(record)
        case .plans: try await applyPlan(record)
        case .logs: try await applyLog(record)
        case .gyms:
            guard record.id.hasPrefix("membership:") || record.id.hasPrefix("venue:") else {
                throw PortableBackupError.invalidRecord
            }
            try await importGym(record)
        case .equipment:
            if record.id.hasPrefix("machine-photo:") {
                try await importMachinePhoto(record)
            } else if record.id.contains(":") {
                try await importMachine(record)
            } else {
                throw PortableBackupError.invalidRecord
            }
        case .exercises:
            try await importExercise(record)
        }
    }
}
