import Foundation

/// What Spindle has written to Apple Health, or was about to.
struct HealthExportLedger: Equatable {
    /// What the user allows during one run, and what each food states.
    struct Access {
        let allowed: Set<String>
        let nutrients: (HealthWriteRecord) -> Set<String>
    }

    private struct Export: Codable, Equatable {
        let record: HealthWriteRecord
        var confirmed = false
        /// Nutrients that could not be written or deleted without access, if any.
        var blocked: Set<String>?
        /// Deleted here and, except for what is blocked, in Apple Health.
        var deleted: Bool?

        /// Still wrong in Apple Health, and can be put right now.
        func isUnblocked(by access: Access) -> Bool {
            blocked.map { !$0.isDisjoint(with: access.allowed) } ?? false
        }
    }

    private var exports: [String: Export] = [:]

    /// Records in the ledger that no longer exist here.
    func removals(
        keeping desired: [String: HealthWriteRecord],
        access: Access
    ) -> [ArraySlice<HealthWriteRecord>] {
        Self.batches(of: exports.filter { id, export in
            desired[id] == nil && (export.deleted != true || export.isUnblocked(by: access))
        }.map(\.value.record))
    }

    /// Records that are new, changed, never confirmed, or missing a nutrient that is allowed now.
    func writes(
        for desired: [String: HealthWriteRecord],
        access: Access
    ) -> [ArraySlice<HealthWriteRecord>] {
        Self.batches(of: desired.filter { id, record in
            guard let export = exports[id], export.record == record, export.confirmed else { return true }
            return export.deleted == true || export.isUnblocked(by: access)
        }.map(\.value))
    }

    mutating func intend(_ records: ArraySlice<HealthWriteRecord>, access: Access) {
        for record in records {
            let blocked = blockedNutrients(of: record, access: access)
                .union(access.nutrients(record).subtracting(access.allowed))
            exports[record.syncID] = Export(record: record, blocked: blocked.isEmpty ? nil : blocked)
        }
    }

    mutating func confirm(_ record: HealthWriteRecord) {
        exports[record.syncID]?.confirmed = true
    }

    /// Forgets a deleted record, or remembers what of it is still in Apple Health.
    mutating func settleDeletion(of record: HealthWriteRecord, access: Access) {
        let blocked = blockedNutrients(of: record, access: access)
        guard !blocked.isEmpty else {
            exports.removeValue(forKey: record.syncID)
            return
        }
        exports[record.syncID]?.blocked = blocked
        exports[record.syncID]?.deleted = true
    }

    /// Apple Health hides a nutrient the user stopped allowing, even from the app that wrote it. So all that
    /// could be there from before counts.
    private func blockedNutrients(of record: HealthWriteRecord, access: Access) -> Set<String> {
        guard let old = exports[record.syncID] else { return [] }
        return access.nutrients(old.record).union(old.blocked ?? []).subtracting(access.allowed)
    }

    /// Every save writes the whole ledger, so one save per record would take minutes for years of food.
    /// A crash repeats at most one batch, and repeating a write or deletion changes nothing.
    private static func batches(of records: [HealthWriteRecord]) -> [ArraySlice<HealthWriteRecord>] {
        stride(from: 0, to: records.count, by: 200).map { records[$0...].prefix(200) }
    }
}

extension HealthExportLedger {
    struct File {
        let url: URL

        func read() throws -> HealthExportLedger {
            guard FileManager.default.fileExists(atPath: url.path) else { return HealthExportLedger() }
            var ledger = HealthExportLedger()
            ledger.exports = try JSONDecoder().decode([String: Export].self, from: Data(contentsOf: url))
            return ledger
        }

        func save(_ ledger: HealthExportLedger) throws {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try JSONEncoder().encode(ledger.exports).write(
                to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        }
    }
}
