import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

/// Collects records created in Bio-Coach for export to Apple Health.
@MainActor
final class AppleHealthWriteback {
    static let enabledKey = "health.exportLocalRecords"
    private let reconciler = HealthExportReconciler(
        file: .applicationSupportDirectory.appending(path: "BioCoach/health-exports.json")
    )

    func reconcile(
        source: AppleHealthKitDataSource,
        wellness: any WellnessRoutineRepositoryProtocol,
        measurements: any MeasurementCheckInStoring,
        isEnabled: @escaping @MainActor () -> Bool
    ) async -> Bool {
        await reconciler.reconcile(
            records: { try await self.localRecords(wellness: wellness, measurements: measurements) },
            writer: source,
            isEnabled: isEnabled
        )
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
}
