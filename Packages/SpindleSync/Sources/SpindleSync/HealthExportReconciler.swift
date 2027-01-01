public import Foundation

/// Writes and deletes the Apple Health copies of records created in Spindle.
public protocol HealthRecordWriting: Sendable {
    /// The nutrients Apple Health accepts now, by name.
    func allowedNutrients() async -> Set<String>
    /// Returns the nutrients left out or left behind, because the user does not allow them.
    func writeSpindleRecord(_ record: HealthWriteRecord) async throws -> Set<String>
    /// Throws `authorizationDenied` while something the user does not allow is left behind.
    func deleteSpindleRecord(_ record: HealthWriteRecord) async throws
}

/// Keeps Apple Health in step with local records, using a ledger that records intent before each write.
@MainActor
public final class HealthExportReconciler {
    private let ledgerFile: HealthExportLedger.File
    private var running = false
    private var needsRefresh = false

    public init(file: URL) {
        ledgerFile = HealthExportLedger.File(url: file)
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
        var ledger = try ledgerFile.read()
        var saved = ledger
        // A declined type changes nothing, and the ledger can be large.
        func save() throws {
            guard ledger != saved else { return }
            try ledgerFile.save(ledger)
            saved = ledger
        }
        let desired = Dictionary(records.map { ($0.syncID, $0) }, uniquingKeysWith: { _, latest in latest })
        var succeeded = true
        for batch in ledger.removals(keeping: desired) {
            let deleted = await Self.run(batch, isEnabled, writer.deleteSpindleRecord)
            deleted.done.forEach { ledger.forget($0.record) }
            succeeded = succeeded && !deleted.hasFailures
            try save()
        }
        for batch in await ledger.writes(for: desired, allowed: writer.allowedNutrients()) where isEnabled() {
            ledger.intend(batch)
            try save()
            let written = await Self.run(batch, isEnabled, writer.writeSpindleRecord)
            written.done.forEach { ledger.confirm($0.record, missing: $0.result) }
            succeeded = succeeded && !written.hasFailures
            try save()
        }
        return succeeded
    }

    /// Tries every record until export is turned off. One the user declined is neither done nor failed: it is
    /// tried again on the next run.
    private static func run<Result>(
        _ records: ArraySlice<HealthWriteRecord>,
        _ isEnabled: @MainActor () -> Bool,
        _ action: (HealthWriteRecord) async throws -> Result
    ) async -> (done: [(record: HealthWriteRecord, result: Result)], hasFailures: Bool) {
        var done: [(record: HealthWriteRecord, result: Result)] = []
        var hasFailures = false
        for record in records where isEnabled() {
            do {
                try await done.append((record, action(record)))
            } catch HealthSyncError.authorizationDenied {
                continue
            } catch {
                hasFailures = true
            }
        }
        return (done, hasFailures)
    }
}
