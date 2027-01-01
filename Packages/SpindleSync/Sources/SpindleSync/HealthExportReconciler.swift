public import Foundation

/// Writes and deletes the Apple Health copies of records created in Spindle.
public protocol HealthRecordWriting: Sendable {
    /// The nutrients the user allows Spindle to write now, by name.
    func allowedNutrients() async -> Set<String>
    /// The nutrients a food states, by name.
    func nutrients(in record: HealthWriteRecord) -> Set<String>
    /// Both leave alone what the user does not allow.
    func writeSpindleRecord(_ record: HealthWriteRecord) async throws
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
        let access = await HealthExportLedger.Access(
            allowed: writer.allowedNutrients(), nutrients: writer.nutrients
        )
        var succeeded = true
        for batch in ledger.removals(keeping: desired, access: access) {
            let deleted = await Self.run(batch, isEnabled, writer.deleteSpindleRecord)
            deleted.done.forEach { ledger.settleDeletion(of: $0, access: access) }
            succeeded = succeeded && !deleted.hasFailures
            try save()
        }
        for batch in ledger.writes(for: desired, access: access) where isEnabled() {
            ledger.intend(batch, access: access)
            try save()
            let written = await Self.run(batch, isEnabled, writer.writeSpindleRecord)
            written.done.forEach { ledger.confirm($0) }
            succeeded = succeeded && !written.hasFailures
            try save()
        }
        return succeeded
    }

    /// Tries every record until export is turned off. One the user declined is neither done nor failed: it is
    /// tried again on the next run.
    private static func run(
        _ records: ArraySlice<HealthWriteRecord>,
        _ isEnabled: @MainActor () -> Bool,
        _ action: (HealthWriteRecord) async throws -> Void
    ) async -> (done: [HealthWriteRecord], hasFailures: Bool) {
        var done: [HealthWriteRecord] = []
        var hasFailures = false
        for record in records where isEnabled() {
            do {
                try await action(record)
                done.append(record)
            } catch HealthSyncError.authorizationDenied {
                continue
            } catch {
                hasFailures = true
            }
        }
        return (done, hasFailures)
    }
}
