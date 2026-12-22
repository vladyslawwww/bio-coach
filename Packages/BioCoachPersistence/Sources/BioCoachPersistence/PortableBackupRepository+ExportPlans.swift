import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func appendTrainingRecords(
        to records: inout [PortableBackup.Record],
        at timestamp: Date,
        includeExercisePhotos: Bool
    ) async throws {
        for plan in try await plans.fetchAll() {
            try records.append(record(
                plan.id.uuidString,
                .plans,
                revision: Self.revision(plan.createdAt),
                updatedAt: plan.createdAt,
                payload: portablePlan(plan)
            ))
        }
        for change in try await plans.fetchChanges() {
            try records.append(record(
                "change:\(change.id.uuidString)",
                .plans,
                revision: Self.revision(change.changedAt),
                updatedAt: change.changedAt,
                payload: portablePlanChange(change)
            ))
        }
        for session in try await workouts.fetchAll() where isUserCreated(session) {
            try records.append(record(
                "workout:\(session.id.uuidString)",
                .logs,
                revision: Self.revision(session.startedAt),
                updatedAt: session.startedAt,
                payload: session
            ))
        }
        if let starterWeek = try await starterWeeks.load(profileID: "primary") {
            try records.append(record(
                "starter-week:primary",
                .plans,
                revision: 0,
                updatedAt: timestamp,
                payload: starterWeek
            ))
        }
        guard let preferences = try await trainingPlan.load()?.venuePreferences else { return }
        try appendGymRecords(
            preferences,
            to: &records,
            at: timestamp,
            includeExercisePhotos: includeExercisePhotos
        )
    }
}
