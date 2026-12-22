import BioCoachDomain
import BioCoachPersistence

extension PortableBackupViewModel {
    func profilePreview(for record: PortableBackup.Record) -> String {
        guard let draft = decode(record, as: IntakeDraft.self) else {
            return "Profile details unavailable"
        }
        return "\(draft.answers.count) saved profile answers"
    }

    func gymPreview(for record: PortableBackup.Record) -> String {
        if
            record.id.hasPrefix("membership:"),
            let membership = decode(record, as: GymMembershipProfile.self)
        {
            return "\(membership.name) • \(membership.monthlyFee.formatted()) "
                + "\(membership.currencyCode) monthly"
        }
        if let venue = decode(record, as: TrainingVenueProfile.self) {
            return "\(venue.name) • \(venue.equipment.count) equipment entries"
        }
        return "Gym details unavailable"
    }

    func equipmentPreview(for record: PortableBackup.Record) -> String {
        if record.id.hasPrefix("machine-photo:") {
            return "Equipment photo • \(record.photos[.exercise]?.count ?? 0) bytes"
        }
        if let preview = decode(record, as: PortableMachinePreview.self) {
            return "\(preview.machine.name) • \(preview.machine.exerciseName)"
        }
        return "Equipment details unavailable"
    }

    func exercisePreview(for record: PortableBackup.Record) -> String {
        guard let exercise = decode(record, as: TrainingExerciseDefinition.self) else {
            return "Exercise details unavailable"
        }
        return "\(exercise.name) • \(exercise.primaryMuscle) • \(exercise.equipment.joined(separator: ", "))"
    }

    func settingsPreview(for record: PortableBackup.Record) -> String {
        if record.id == "training-plan", let plan = decode(record, as: TrainingPlanSnapshot.self) {
            return "Training plan • monthly gym fee \(plan.monthlyFee.formatted())"
        }
        if record.id == "water-routine", let routine = decode(record, as: WaterRoutine.self) {
            return "Water routine • \(routine.bottleAmountMillilitres) ml bottle"
        }
        if
            record.id == "measurement-schedule",
            let schedule = decode(record, as: PortableMeasurementSchedulePreview.self)
        {
            return "Check-in schedule • \(schedule.weekdays.count) weekdays • minute \(schedule.minuteOfDay)"
        }
        if
            record.id == "coach-preferences",
            let preferences = decode(record, as: CoachPreferenceSnapshot.self)
        {
            return "Coach timing • \(preferences.choices.count) saved choices"
        }
        if
            record.id.hasPrefix("supplement-schedule:"),
            let schedule = decode(record, as: SupplementSchedule.self)
        {
            return "Supplement routine • \(schedule.name) • \(schedule.amount) \(schedule.unit)"
        }
        if
            record.id.hasPrefix("preference:"),
            let preference = decode(record, as: PortablePreference.self)
        {
            return preferencePreview(preference)
        }
        return "Personal settings changed"
    }

    private func preferencePreview(_ preference: PortablePreference) -> String {
        switch preference.kind {
        case .boolean:
            Bool(preference.value).map { "Personal setting • \($0 ? "on" : "off")" }
                ?? "Personal setting changed"
        case .integer:
            Int(preference.value).map { "Personal setting • \($0)" } ?? "Personal setting changed"
        }
    }
}
