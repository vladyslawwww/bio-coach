import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func appendProfileAndSettings(
        to records: inout [PortableBackup.Record],
        at timestamp: Date
    ) async throws {
        let draft = try await intake.load(profileID: "primary")
        if IntakeQuestion.allCases.contains(where: { draft.answer(for: $0) != nil }) {
            try records.append(record("primary", .profile, revision: 0, updatedAt: timestamp, payload: draft))
        }

        let trainingSnapshot = try await trainingPlan.load()
        if let savedPlan = trainingSnapshot {
            let safePlan = copy(savedPlan, venuePreferences: nil)
            try records.append(record(
                "training-plan",
                .settings,
                revision: 0,
                updatedAt: timestamp,
                payload: safePlan
            ))
        }
        if let preferences = trainingSnapshot?.venuePreferences {
            try records.append(record(
                "venue-settings",
                .settings,
                revision: 0,
                updatedAt: timestamp,
                payload: PortableTrainingVenueSettings(preferences)
            ))
        }
        for value in await userSettings.portableValues() {
            try records.append(record(
                "preference:\(value.key)",
                .settings,
                revision: 0,
                updatedAt: timestamp,
                payload: value.preference
            ))
        }
        let coachPreferences = try await coachPreferences.fetch()
        if coachPreferences.revision > 0 || !coachPreferences.choices.isEmpty {
            try records.append(record(
                "coach-preferences",
                .settings,
                revision: coachPreferences.revision,
                updatedAt: timestamp,
                payload: coachPreferences
            ))
        }
    }
}
