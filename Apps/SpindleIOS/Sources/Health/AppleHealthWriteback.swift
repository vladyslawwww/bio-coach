import Foundation
import SpindleDomain
import SpindlePersistence
import SpindleSync

/// Collects records created in Spindle for export to Apple Health.
@MainActor
final class AppleHealthWriteback {
    static let enabledKey = "health.exportLocalRecords"
    private let reconciler = HealthExportReconciler(
        file: .applicationSupportDirectory.appending(path: "Spindle/health-exports.json")
    )

    func reconcile(
        source: AppleHealthKitDataSource,
        wellness: WellnessRoutineRepository,
        measurements: any MeasurementCheckInStoring,
        food: FoodRepository?,
        isEnabled: @escaping @MainActor () -> Bool
    ) async -> Bool {
        await reconciler.reconcile(
            records: {
                // Without the log every food would look deleted.
                guard let food else { throw FoodLogError.unavailable }
                let eaten = try await food.entries(in: DateInterval(start: .distantPast, end: .distantFuture))
                return try await self.localRecords(wellness: wellness, measurements: measurements)
                    + eaten.compactMap(HealthWriteRecord.init)
            },
            writer: source,
            isEnabled: isEnabled
        )
    }

    private func localRecords(
        wellness: WellnessRoutineRepository,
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
        records.append(contentsOf: logs.caffeineLogs.map { log in
            HealthWriteRecord(id: log.id, kind: .caffeine, start: log.loggedAt, value: Double(log.milligrams))
        })
        return records
    }
}
