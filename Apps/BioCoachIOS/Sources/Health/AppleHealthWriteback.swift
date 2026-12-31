import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

/// Reconciles local records by stable identifier using a durable write intent.
@MainActor
final class AppleHealthWriteback {
    static let enabledKey = "health.exportLocalRecords"
    private let file = URL.applicationSupportDirectory.appending(path: "BioCoach/health-exports.json")
    private struct Export: Codable {
        let record: HealthWriteRecord
        var confirmed: Bool
    }

    private var running = false
    private var needsRefresh = false

    func reconcile(
        source: AppleHealthKitDataSource,
        wellness: any WellnessRoutineRepositoryProtocol,
        measurements: any MeasurementCheckInStoring,
        isEnabled: @MainActor () -> Bool
    ) async -> Bool {
        needsRefresh = true
        guard !running else { return true }
        running = true
        defer { running = false }
        var succeeded = true
        repeat {
            needsRefresh = false
            guard isEnabled() else { return succeeded }
            do {
                let desired = try await localRecords(wellness: wellness, measurements: measurements)
                succeeded = try await updateExports(desired, source: source, isEnabled: isEnabled)
            } catch {
                succeeded = false
            }
        } while needsRefresh
        return succeeded
    }

    private func localRecords(
        wellness: any WellnessRoutineRepositoryProtocol,
        measurements: any MeasurementCheckInStoring
    ) async throws -> [HealthWriteRecord] {
        async let workouts = TrainingSessionStore.localRepository.fetchAll()
        async let cardio = ConditioningSessionRepository.local.sessions()
        async let body = measurements.snapshot()
        async let routine = wellness.snapshot()
        let (sessions, conditioning, checkIns, logs) = try await (workouts, cardio, body, routine)
        var records = sessions.compactMap(HealthWriteRecord.init)
        records.append(contentsOf: conditioning.map(HealthWriteRecord.init))
        records.append(contentsOf: checkIns.checkIns.flatMap(\.readings).compactMap(HealthWriteRecord.init))
        records.append(contentsOf: logs.waterLogs.compactMap { log in
            guard log.source == .manualEntry, log.beverageKind == .water else { return nil }
            return HealthWriteRecord(
                id: log.id, kind: .water, start: log.loggedAt, value: Double(log.amountMillilitres)
            )
        })
        records.append(contentsOf: logs.allCaffeineLogs.map { log in
            HealthWriteRecord(id: log.id, kind: .caffeine, start: log.loggedAt, value: Double(log.milligrams))
        })
        return records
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

    private func updateExports(
        _ records: [HealthWriteRecord],
        source: AppleHealthKitDataSource,
        isEnabled: @MainActor () -> Bool
    ) async throws -> Bool {
        var ledger = try readLedger()
        let desired = Dictionary(records.map { ($0.syncID, $0) }, uniquingKeysWith: { _, latest in latest })
        var succeeded = true
        for (id, exported) in ledger where desired[id] == nil {
            guard isEnabled() else { return succeeded }
            do {
                try await source.deleteBioCoachRecord(exported.record)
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
                try await source.writeBioCoachRecord(record)
                ledger[id]?.confirmed = true
                try saveLedger(ledger)
            } catch HealthSyncError.authorizationDenied {
                continue
            } catch {
                succeeded = false
            }
        }
        return succeeded
    }
}
