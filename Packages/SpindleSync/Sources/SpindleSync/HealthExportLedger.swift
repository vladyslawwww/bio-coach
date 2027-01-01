import Foundation

/// What Spindle has written to Apple Health, or was about to.
struct HealthExportLedger: Equatable {
    private struct Export: Codable, Equatable {
        let record: HealthWriteRecord
        /// False while a write or deletion may have stopped halfway.
        var confirmed = false
        /// Nutrients that Apple Health may still lack or hold an old number for, if any. A nutrient stays
        /// here until it was allowed during a write or deletion. Apple Health hides a nutrient the user
        /// stopped allowing, even from the app that wrote it.
        var unsettled: Set<String>?
        /// Deleted here and, except for what is unsettled, in Apple Health.
        var deleted: Bool?

        func needsAnotherRun(allowed: Set<String>) -> Bool {
            !confirmed || !(unsettled ?? []).isDisjoint(with: allowed)
        }
    }

    private var exports: [String: Export] = [:]

    /// Records in the ledger that no longer exist here.
    func removals(
        keeping desired: [String: HealthWriteRecord], allowed: Set<String>
    ) -> [ArraySlice<HealthWriteRecord>] {
        Self.batches(of: exports.filter { id, export in
            desired[id] == nil && (export.deleted != true || export.needsAnotherRun(allowed: allowed))
        }.map(\.value.record))
    }

    /// Records that are new, changed, never confirmed, or missing a nutrient that is allowed now.
    func writes(
        for desired: [String: HealthWriteRecord], allowed: Set<String>
    ) -> [ArraySlice<HealthWriteRecord>] {
        Self.batches(of: desired.filter { id, record in
            guard
                let export = exports[id], export.record == record,
                export.deleted != true else { return true }
            return export.needsAnotherRun(allowed: allowed)
        }.map(\.value))
    }

    /// Call before the change, so that one that stops halfway is finished later.
    mutating func intend(
        to change: Change,
        _ records: ArraySlice<HealthWriteRecord>,
        nutrients: (HealthWriteRecord) -> Set<String>
    ) {
        for record in records {
            var unsettled = change == .write ? nutrients(record) : []
            if let old = exports[record.syncID] {
                unsettled.formUnion(old.unsettled ?? [])
                if old.deleted != true {
                    unsettled.formUnion(nutrients(old.record))
                }
            }
            exports[record.syncID] = Export(
                record: record,
                unsettled: unsettled.isEmpty ? nil : unsettled,
                deleted: change == .delete ? true : nil
            )
        }
    }

    enum Change {
        case write, delete
    }

    /// Takes the nutrients that were allowed during the change. Forgets a record once all of it is deleted.
    mutating func settle(_ record: HealthWriteRecord, allowed: Set<String>) {
        guard var export = exports[record.syncID] else { return }
        let left = (export.unsettled ?? []).subtracting(allowed)
        export.confirmed = true
        export.unsettled = left.isEmpty ? nil : left
        exports[record.syncID] = export.deleted == true && left.isEmpty ? nil : export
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
