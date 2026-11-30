import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func appendManualDailyCheckIns(to records: inout [PortableBackup.Record]) async throws {
        for snapshot in try await healthSnapshots.fetchAll() {
            let portableSnapshot = PortableManualDailyCheckIn(snapshot)
            guard
                portableSnapshot.mood != nil || portableSnapshot.sleep != nil || portableSnapshot
                    .nutrition != nil
            else { continue }
            try records.append(record(
                "daily-check-in:\(snapshot.id)",
                .logs,
                revision: Self.revision(snapshot.day),
                updatedAt: snapshot.day,
                payload: portableSnapshot
            ))
        }
    }

    func appendWellnessRecords(to records: inout [PortableBackup.Record], at timestamp: Date) async throws {
        let snapshot = try await wellness.snapshot()
        if let routine = snapshot.waterRoutine {
            try records.append(record(
                "water-routine", .settings, revision: 0, updatedAt: timestamp, payload: routine
            ))
        }
        if let schedule = snapshot.activeSupplementSchedule {
            try records.append(record(
                "supplement-schedule:\(schedule.id.uuidString)",
                .settings,
                revision: 0,
                updatedAt: timestamp,
                payload: schedule
            ))
        }
        for log in snapshot.waterLogs where log.source == .manualEntry {
            try records.append(record(
                "water:\(log.id.uuidString)",
                .logs,
                revision: Self.revision(log.loggedAt),
                updatedAt: log.loggedAt,
                payload: log
            ))
        }
        for log in snapshot.supplementLogs where log.source == .manualEntry {
            try records.append(record(
                "supplement:\(log.id.uuidString)",
                .logs,
                revision: Self.revision(log.loggedAt),
                updatedAt: log.loggedAt,
                payload: log
            ))
        }
    }

    func isUserCreated(_ session: WorkoutSession) -> Bool {
        session.source == .manualEntry || session.source == .appleWatch
    }
}
