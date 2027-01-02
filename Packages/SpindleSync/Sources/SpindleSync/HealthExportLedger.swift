import Foundation

/// What Spindle has written to Apple Health, or was about to.
struct HealthExportLedger: Equatable {
    private struct Export: Codable, Equatable {
        let record: HealthWriteRecord
        /// False while a write or deletion may have stopped halfway.
        var confirmed = false
        /// Nutrients that Apple Health may hold. It hides those the user stopped allowing, even from the app
        /// that wrote them, so they stay here until they were allowed during a deletion.
        var written: Set<String>?
        /// Nutrients that Apple Health may lack or hold an old number for.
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

    /// Drops a deleted food of which nothing was ever written, so that no trace of it stays here.
    mutating func forgetUnwritten(
        keeping desired: [String: HealthWriteRecord],
        nutrients: (HealthWriteRecord) -> Set<String>
    ) {
        exports = exports.filter { id, export in
            desired[id] != nil || export.written != nil || nutrients(export.record).isEmpty
        }
    }

    /// Call before the change, so that one that stops halfway is finished later.
    mutating func intend(
        to change: Change,
        _ records: ArraySlice<HealthWriteRecord>,
        allowed: Set<String>,
        nutrients: (HealthWriteRecord) -> Set<String>
    ) {
        for record in records {
            let stated = change == .write ? nutrients(record) : []
            let written = (exports[record.syncID]?.written ?? []).union(stated.intersection(allowed))
            exports[record.syncID] = Export(
                record: record,
                written: written.nilIfEmpty,
                unsettled: written.union(stated).nilIfEmpty,
                deleted: change == .delete ? true : nil
            )
        }
    }

    enum Change {
        case write, delete
    }

    /// Takes the nutrients that were allowed during the change, and those the food states. Forgets a record
    /// once all of it is deleted.
    mutating func settle(_ record: HealthWriteRecord, allowed: Set<String>, nutrients stated: Set<String>) {
        guard var export = exports[record.syncID] else { return }
        let isDeleted = export.deleted == true
        let now = isDeleted ? [] : stated.intersection(allowed)
        export.confirmed = true
        export.written = (export.written ?? []).subtracting(allowed).union(now).nilIfEmpty
        export.unsettled = (export.unsettled ?? []).subtracting(allowed).nilIfEmpty
        exports[record.syncID] = isDeleted && export.unsettled == nil ? nil : export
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

private extension Set {
    var nilIfEmpty: Self? {
        isEmpty ? nil : self
    }
}
