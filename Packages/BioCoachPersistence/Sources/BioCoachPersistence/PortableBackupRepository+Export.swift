import BioCoachDomain
public import Foundation

public extension PortableBackupRepository {
    func exportData(includeProgressPhotos: Bool, includeExercisePhotos: Bool) async throws -> Data {
        try await exportBackup(
            includeProgressPhotos: includeProgressPhotos,
            includeExercisePhotos: includeExercisePhotos
        ).encoded(
            includeProfilePhotos: includeProgressPhotos,
            includeExercisePhotos: includeExercisePhotos
        )
    }

    func exportBackup(
        includeProgressPhotos: Bool,
        includeExercisePhotos: Bool
    ) async throws -> PortableBackup {
        var records: [PortableBackup.Record] = []
        let timestamp = Date(timeIntervalSince1970: 0)
        try await appendProfileAndSettings(to: &records, at: timestamp)
        let goals = try await progressGoals.load()
        if goals != ProgressGoals() {
            try records.append(record(
                "progress-goals",
                .settings,
                revision: 0,
                updatedAt: timestamp,
                payload: goals
            ))
        }
        try await appendTrainingRecords(
            to: &records,
            at: timestamp,
            includeExercisePhotos: includeExercisePhotos
        )
        try await appendWellnessRecords(to: &records, at: timestamp)
        try await appendMeasurementRecords(
            to: &records,
            at: timestamp,
            includeProgressPhotos: includeProgressPhotos
        )
        try await appendManualDailyCheckIns(to: &records)
        return try PortableBackup(records: records)
    }
}
