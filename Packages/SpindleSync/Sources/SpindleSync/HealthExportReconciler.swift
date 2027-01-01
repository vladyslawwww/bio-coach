public import Foundation

/// Writes and deletes the Apple Health copies of records created in Spindle.
public protocol HealthRecordWriting: Sendable {
    func writeSpindleRecord(_ record: HealthWriteRecord) async throws
    func deleteSpindleRecord(_ record: HealthWriteRecord) async throws
}

/// Keeps Apple Health in step with local records, using a ledger that records intent before each write.
@MainActor
public final class HealthExportReconciler {
    private struct Export: Codable {
        let record: HealthWriteRecord
        var confirmed: Bool
    }

    private let file: URL
    private var running = false
    private var needsRefresh = false

    public init(file: URL) {
        self.file = file
    }

    /// Returns false when some records need another try. A call during a run makes that run repeat.
    public func reconcile(
        records: @escaping @MainActor () async throws -> [HealthWriteRecord],
        writer: any HealthRecordWriting,
        isEnabled: @escaping @MainActor () -> Bool
    ) async -> Bool {
        needsRefresh = true
        guard !running else { return true }
        running = true
        // A view update can cancel its caller. The run must still finish the write it started.
        return await Task {
            defer { running = false }
            var succeeded = true
            while needsRefresh, isEnabled() {
                needsRefresh = false
                do {
                    succeeded = try await export(records(), to: writer, isEnabled: isEnabled)
                } catch {
                    succeeded = false
                }
            }
            return succeeded
        }.value
    }

    private func export(
        _ records: [HealthWriteRecord],
        to writer: any HealthRecordWriting,
        isEnabled: @MainActor () -> Bool
    ) async throws -> Bool {
        var ledger = try readLedger()
        let desired = Dictionary(records.map { ($0.syncID, $0) }, uniquingKeysWith: { _, latest in latest })
        var succeeded = true
        let removed = ledger.filter { desired[$0.key] == nil }.map { ($0.key, $0.value.record) }
        for batch in Self.batches(of: removed) {
            for (id, record) in batch where isEnabled() {
                do {
                    try await writer.deleteSpindleRecord(record)
                    ledger.removeValue(forKey: id)
                } catch {
                    succeeded = false
                }
            }
            try saveLedger(ledger)
        }
        let changed = desired
            .filter { ledger[$0.key]?.record != $0.value || ledger[$0.key]?.confirmed != true }
        for batch in Self.batches(of: changed.map { ($0.key, $0.value) }) {
            guard isEnabled() else { return succeeded }
            for (id, record) in batch {
                ledger[id] = Export(record: record, confirmed: false)
            }
            try saveLedger(ledger)
            for (id, record) in batch where isEnabled() {
                do {
                    try await writer.writeSpindleRecord(record)
                    ledger[id]?.confirmed = true
                } catch HealthSyncError.authorizationDenied {
                    // The user declined this type. It stays unconfirmed until access is granted.
                    continue
                } catch {
                    succeeded = false
                }
            }
            try saveLedger(ledger)
        }
        return succeeded
    }

    /// Every save writes the whole ledger, so one save per record would take minutes for years of food.
    /// A crash repeats at most one batch, and repeating a write or deletion changes nothing.
    private static func batches(of records: [(String, HealthWriteRecord)]) -> [ArraySlice<(
        String,
        HealthWriteRecord
    )>] {
        stride(from: 0, to: records.count, by: 200).map { records[$0...].prefix(200) }
    }

    private func readLedger() throws -> [String: Export] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        return try JSONDecoder().decode([String: Export].self, from: Data(contentsOf: file))
    }

    private func saveLedger(_ ledger: [String: Export]) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(ledger).write(
            to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }
}
