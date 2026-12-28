import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func applyProfile(_ record: PortableBackup.Record) async throws {
        let draft = try decode(record, as: IntakeDraft.self)
        guard draft.profileID == record.id else { throw PortableBackupError.invalidRecord }
        try await intake.replace(draft)
    }

    func applySetting(_ record: PortableBackup.Record) async throws {
        switch record.id {
        case "training-plan":
            let imported = try decode(record, as: TrainingPlanSnapshot.self)
            let currentPreferences = try await trainingPlan.load()?.venuePreferences
            try await trainingPlan.save(copy(imported, venuePreferences: currentPreferences))
        case "water-routine":
            try await wellness.saveWaterRoutine(decode(record, as: WaterRoutine.self))
        case "caffeine-policy":
            try await wellness.saveCaffeinePolicy(decode(record, as: CaffeinePolicy.self))
        case "active-supplement-schedule":
            try await wellness.saveSupplementSchedule(decode(record, as: SupplementSchedule.self))
        case "coach-preferences":
            let snapshot = try decode(record, as: CoachPreferenceSnapshot.self)
            guard snapshot.revision == record.revision else { throw PortableBackupError.invalidRecord }
            try await coachPreferences.restore(snapshot)
        case "measurement-schedule":
            try await applyMeasurementSchedule(record)
        case "progress-goals":
            try await applyProgressGoals(record)
        case "venue-settings":
            try await applyVenueSettings(record)
        default:
            try await applyPrefixedSetting(record)
        }
    }

    private func applyProgressGoals(_ record: PortableBackup.Record) async throws {
        let incoming = try decode(record, as: ProgressGoals.self)
        let current = try await progressGoals.load()
        guard try await progressGoals.replace(incoming, ifCurrent: current) else {
            throw PortableBackupError.invalidRecord
        }
    }

    private func applyPrefixedSetting(_ record: PortableBackup.Record) async throws {
        if record.id.hasPrefix("supplement-schedule:") {
            try await applySupplementSchedule(record)
        } else if record.id.hasPrefix("preference:") {
            try await applyPreference(record)
        } else {
            throw PortableBackupError.invalidRecord
        }
    }

    func applyMeasurementSchedule(_ record: PortableBackup.Record) async throws {
        let portable = try decode(record, as: PortableMeasurementSchedule.self)
        guard Set(portable.weekdays).count == portable.weekdays.count else {
            throw PortableBackupError.invalidRecord
        }
        let validated: MeasurementCheckInSchedule
        do {
            validated = try MeasurementCheckInSchedule(
                weekdays: Set(portable.weekdays),
                minuteOfDay: portable.minuteOfDay,
                includesProgressPhoto: portable.includesProgressPhoto
            )
        } catch {
            throw PortableBackupError.invalidRecord
        }
        try await measurements.saveSchedule(validated)
    }

    func applyVenueSettings(_ record: PortableBackup.Record) async throws {
        let imported = try decode(record, as: PortableTrainingVenueSettings.self)
        guard imported.explorationFrequencySessions >= 0 else {
            throw PortableBackupError.invalidRecord
        }
        let snapshot = try await trainingPlan.load() ?? emptyTrainingPlan()
        var preferences = snapshot.venuePreferences ?? TrainingVenuePreferences()
        preferences.defaultMembershipID = imported.defaultMembershipID
        preferences.defaultVenueID = imported.defaultVenueID
        preferences.explorationFrequencySessions = imported.explorationFrequencySessions
        preferences.suggestsTrials = imported.suggestsTrials
        preferences.adaptsToVenueEquipment = imported.adaptsToVenueEquipment
        preferences.preferredDemoSources = imported.preferredDemoSources
        try await trainingPlan.save(copy(snapshot, venuePreferences: preferences))
    }

    func applySupplementSchedule(_ record: PortableBackup.Record) async throws {
        let schedule = try decode(record, as: SupplementSchedule.self)
        guard record.id == "supplement-schedule:\(schedule.id.uuidString)" else {
            throw PortableBackupError.invalidRecord
        }
        try await wellness.saveSupplementStackItem(schedule)
    }

    func applyPreference(_ record: PortableBackup.Record) async throws {
        try await userSettings.restore(
            key: record.id.replacingOccurrences(of: "preference:", with: ""),
            value: decode(record, as: PortablePreference.self)
        )
    }
}
