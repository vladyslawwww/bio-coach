import Foundation

/// What Spindle has written to Apple Health, or was about to.
struct HealthExportLedger: Equatable {
    private struct Export: Codable, Equatable {
        let record: HealthWriteRecord
        var confirmed: Bool
        /// Nutrients Apple Health did not accept, if any.
        var missing: Set<String>?
    }

    private var exports: [String: Export] = [:]

    /// Records in the ledger that no longer exist here.
    func removals(keeping desired: [String: HealthWriteRecord]) -> [ArraySlice<HealthWriteRecord>] {
        Self.batches(of: exports.filter { desired[$0.key] == nil }.map(\.value.record))
    }

    /// Records that are new, changed, never confirmed, or missing a nutrient that is allowed now.
    func writes(
        for desired: [String: HealthWriteRecord],
        allowed: Set<String>
    ) -> [ArraySlice<HealthWriteRecord>] {
        Self.batches(of: desired.filter { id, record in
            guard let export = exports[id], export.record == record, export.confirmed else { return true }
            return export.missing.map { !$0.isDisjoint(with: allowed) } ?? false
        }.map(\.value))
    }

    mutating func intend(_ records: ArraySlice<HealthWriteRecord>) {
        for record in records {
            exports[record.syncID] = Export(record: record, confirmed: false)
        }
    }

    mutating func confirm(_ record: HealthWriteRecord, missing: Set<String>) {
        exports[record.syncID]?.confirmed = true
        exports[record.syncID]?.missing = missing.isEmpty ? nil : missing
    }

    mutating func forget(_ record: HealthWriteRecord) {
        exports.removeValue(forKey: record.syncID)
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
