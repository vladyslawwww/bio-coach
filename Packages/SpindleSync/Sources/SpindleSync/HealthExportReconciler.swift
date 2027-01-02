public import Foundation

/// Writes and deletes the Apple Health copies of records created in Spindle.
public protocol HealthRecordWriting: Sendable {
    /// The nutrients the user allows Spindle to write now, by name.
    func allowedNutrients() async -> Set<String>
    /// The nutrients a food states, by name.
    func nutrients(in record: HealthWriteRecord) -> Set<String>
    /// Writes at most the `planned` nutrients, as the ledger must name a nutrient before it can exist.
    /// Both leave alone what the user does not allow, and return the nutrients that were allowed throughout.
    func writeSpindleRecord(_ record: HealthWriteRecord, planned: Set<String>) async throws -> Set<String>
    func deleteSpindleRecord(_ record: HealthWriteRecord) async throws -> Set<String>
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
        let allowed = await writer.allowedNutrients()
        func run(
            _ change: HealthExportLedger.Change,
            _ batch: ArraySlice<HealthWriteRecord>
        ) async throws -> Bool {
            ledger.intend(to: change, batch, allowed: allowed, nutrients: writer.nutrients)
            try save()
            var succeeded = true
            for record in batch where isEnabled() {
                do {
                    let settled = switch change {
                    case .write: try await writer.writeSpindleRecord(record, planned: allowed)
                    case .delete: try await writer.deleteSpindleRecord(record)
                    }
                    ledger.settle(record, allowed: settled, nutrients: writer.nutrients(in: record))
                } catch HealthSyncError.authorizationDenied {
                    // Neither done nor failed: it is tried again on the next run.
                    continue
                } catch {
                    succeeded = false
                }
            }
            try save()
            return succeeded
        }
        var succeeded = true
        ledger.forgetUnwritten(keeping: desired, nutrients: writer.nutrients)
        try save()
        for batch in ledger.removals(keeping: desired, allowed: allowed) where isEnabled() {
            succeeded = try await run(.delete, batch) && succeeded
        }
        for batch in ledger.writes(for: desired, allowed: allowed) where isEnabled() {
            succeeded = try await run(.write, batch) && succeeded
        }
        return succeeded
    }
}
