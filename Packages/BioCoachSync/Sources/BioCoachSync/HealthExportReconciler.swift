public import Foundation

/// Writes and deletes the Apple Health copies of records created in Bio-Coach.
public protocol HealthRecordWriting: Sendable {
    func writeBioCoachRecord(_ record: HealthWriteRecord) async throws
    func deleteBioCoachRecord(_ record: HealthWriteRecord) async throws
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
        for (id, exported) in ledger where desired[id] == nil {
            guard isEnabled() else { return succeeded }
            do {
                try await writer.deleteBioCoachRecord(exported.record)
                ledger.removeValue(forKey: id)
                try saveLedger(ledger)
            } catch {
                succeeded = false
            }
        }
        for (id, record) in desired where ledger[id]?.record != record || ledger[id]?.confirmed != true {
            guard isEnabled() else { return succeeded }
            do {
                ledger[id] = Export(record: record, confirmed: false)
                try saveLedger(ledger)
                try await writer.writeBioCoachRecord(record)
                ledger[id]?.confirmed = true
                try saveLedger(ledger)
            } catch HealthSyncError.authorizationDenied {
                // The user declined this type. It stays unconfirmed until access is granted.
                continue
            } catch {
                succeeded = false
            }
        }
        return succeeded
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
