import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func applyLog(_ record: PortableBackup.Record) async throws {
        if record.id.hasPrefix("daily-check-in:") {
            try await applyDailyCheckIn(record)
        } else if record.id.hasPrefix("workout:") {
            try await applyWorkout(record)
        } else if record.id.hasPrefix("water:") {
            try await applyWaterLog(record)
        } else if record.id.hasPrefix("supplement:") {
            try await applySupplementLog(record)
        } else if record.id.hasPrefix("caffeine:") {
            try await applyCaffeineLog(record)
        } else if record.id.hasPrefix("measurement:") {
            try await applyMeasurement(record)
        } else if record.id.hasPrefix("measurement-selection:") {
            try await applyMeasurementSelection(record)
        } else if record.id.hasPrefix("progress-photo:") {
            try await importProgressPhoto(record)
        } else {
            throw PortableBackupError.invalidRecord
        }
    }

    func applyDailyCheckIn(_ record: PortableBackup.Record) async throws {
        let imported = try decode(record, as: PortableManualDailyCheckIn.self)
        guard
            record.id == "daily-check-in:\(imported.id)",
            record.revision == Self.revision(imported.day),
            imported.mood != nil || imported.sleep != nil || imported.nutrition != nil,
            imported.nutrition.map({ Set($0.reportedFields).count == $0.reportedFields.count }) ?? true
        else { throw PortableBackupError.invalidRecord }
        let manual = DailyHealthSnapshot(
            id: imported.id,
            day: imported.day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: imported.sleep,
            nutrition: imported.nutrition?.restored(),
            mood: imported.mood,
            workouts: [],
            importedActivities: [],
            heart: nil,
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )
        try await healthSnapshots.upsert(manual)
    }

    func applyWorkout(_ record: PortableBackup.Record) async throws {
        let session = try decode(record, as: WorkoutSession.self)
        guard
            record.id == "workout:\(session.id.uuidString)",
            session.source == .manualEntry || session.source == .appleWatch
        else { throw PortableBackupError.invalidRecord }
        try await workouts.upsert(session)
    }

    func applyWaterLog(_ record: PortableBackup.Record) async throws {
        let log = try decode(record, as: WaterIntakeLog.self)
        guard record.id == "water:\(log.id.uuidString)", log.source == .manualEntry else {
            throw PortableBackupError.invalidRecord
        }
        try await wellness.restoreWaterLog(log)
    }

    func applySupplementLog(_ record: PortableBackup.Record) async throws {
        let log = try decode(record, as: SupplementIntakeLog.self)
        guard record.id == "supplement:\(log.id.uuidString)", log.source == .manualEntry else {
            throw PortableBackupError.invalidRecord
        }
        try await wellness.restoreSupplementLog(log)
    }

    func applyCaffeineLog(_ record: PortableBackup.Record) async throws {
        let log = try decode(record, as: CaffeineIntakeLog.self)
        guard record.id == "caffeine:\(log.id.uuidString)" else {
            throw PortableBackupError.invalidRecord
        }
        try await wellness.restoreCaffeineLog(log)
    }
}
