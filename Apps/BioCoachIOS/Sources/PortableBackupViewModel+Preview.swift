import BioCoachDomain
import BioCoachPersistence
import Foundation

private struct PortableMachinePreview: Decodable {
    let machine: GymMachineProfile
}

private struct PortableMeasurementSchedulePreview: Decodable {
    let weekdays: [Int]
    let minuteOfDay: Int
}

private struct PortableDailyCheckInPreview: Decodable {
    let mood: MoodCheckIn?
    let sleep: SleepRecord?
    let nutrition: PortableDailyNutritionPreview?
}

private struct PortableDailyNutritionPreview: Decodable {
    let caloriesKcal: Int
    let proteinGrams: Double
}

extension PortableBackupViewModel {
    func preview(for record: PortableBackup.Record) -> String {
        switch record.category {
        case .profile:
            guard let draft = decode(record, as: IntakeDraft.self)
            else { return "Profile details unavailable" }
            return "\(draft.answers.count) saved profile answers"
        case .settings:
            return settingsPreview(for: record)
        case .plans:
            return planPreview(for: record)
        case .logs:
            return logPreview(for: record)
        case .gyms:
            return gymPreview(for: record)
        case .equipment:
            return equipmentPreview(for: record)
        case .exercises:
            return exercisePreview(for: record)
        }
    }

    private func gymPreview(for record: PortableBackup.Record) -> String {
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

    private func equipmentPreview(for record: PortableBackup.Record) -> String {
        if record.id.hasPrefix("machine-photo:") {
            return "Equipment photo • \(record.photos[.exercise]?.count ?? 0) bytes"
        }
        if let preview = decode(record, as: PortableMachinePreview.self) {
            return "\(preview.machine.name) • \(preview.machine.exerciseName)"
        }
        return "Equipment details unavailable"
    }

    private func exercisePreview(for record: PortableBackup.Record) -> String {
        guard let exercise = decode(record, as: TrainingExerciseDefinition.self) else {
            return "Exercise details unavailable"
        }
        return "\(exercise.name) • \(exercise.primaryMuscle) • \(exercise.equipment.joined(separator: ", "))"
    }

    private func settingsPreview(for record: PortableBackup.Record) -> String {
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

    private func planPreview(for record: PortableBackup.Record) -> String {
        if record.id.hasPrefix("starter-week:"), let week = decode(record, as: StarterWeek.self) {
            return "Starter week • \(week.sessions.count) planned sessions"
        }
        if record.id.hasPrefix("change:"), let change = decode(record, as: ActivityPlanChange.self) {
            let activity = change.after?.activityKind ?? change.before.activityKind
            return "Plan change • \(String(describing: activity)) • "
                + change.changedAt.formatted(date: .abbreviated, time: .shortened)
        }
        if let plan = decode(record, as: PlannedActivityBlock.self) {
            return "\(String(describing: plan.activityKind)) • "
                + plan.startDate.formatted(date: .abbreviated, time: .shortened)
        }
        return "Plan details unavailable"
    }

    private func logPreview(for record: PortableBackup.Record) -> String {
        if record.id.hasPrefix("daily-check-in:") {
            return manualDailyCheckInPreview(record)
        }
        if
            record.id.hasPrefix("workout:"),
            let workout = decode(record, as: WorkoutSession.self),
            workout.source == .manualEntry || workout.source == .appleWatch
        {
            let firstSet = workout.sets.first
                .map { " • \($0.exerciseName) \($0.loadKg.formatted()) kg × \($0.reps)" } ?? ""
            return "Workout • \(workout.durationMinutes) min • \(workout.sets.count) sets\(firstSet)"
        }
        if
            record.id.hasPrefix("water:"),
            let log = decode(record, as: WaterIntakeLog.self),
            log.source == .manualEntry
        {
            return "Water • \(log.amountMillilitres) ml • "
                + log.loggedAt.formatted(date: .abbreviated, time: .shortened)
        }
        if
            record.id.hasPrefix("supplement:"),
            let log = decode(record, as: SupplementIntakeLog.self),
            log.source == .manualEntry
        {
            return "Supplement • \(log.scheduleName) • \(log.amount) \(log.unit)"
        }
        if record.id.hasPrefix("measurement:"), let checkIn = decode(record, as: MeasurementCheckIn.self) {
            let readings = checkIn.readings.filter { $0.source == .manualEntry }.map {
                "\(String(describing: $0.kind)): \($0.value.formatted()) \($0.kind.unit)"
            }
            return readings.isEmpty ? "Measurement check-in • no manual readings" : readings
                .joined(separator: " • ")
        }
        if
            record.id.hasPrefix("measurement-selection:"),
            let selection = decode(record, as: MeasurementReadingSelection.self)
        {
            return "Selected \(String(describing: selection.kind)) reading • "
                + String(selection.readingID.uuidString.prefix(8))
        }
        if record.id.hasPrefix("progress-photo:") {
            return progressPhotoPreview(record)
        }
        return "Log details unavailable"
    }

    private func manualDailyCheckInPreview(_ record: PortableBackup.Record) -> String {
        guard let checkIn = decode(record, as: PortableDailyCheckInPreview.self) else {
            return "Daily check-in details unavailable"
        }
        return dailyCheckInPreview(checkIn)
    }

    private func progressPhotoPreview(_ record: PortableBackup.Record) -> String {
        "Progress photo • \(record.photos[.progress]?.count ?? 0) bytes"
    }

    private func dailyCheckInPreview(_ checkIn: PortableDailyCheckInPreview) -> String {
        var details: [String] = []
        if let mood = checkIn.mood {
            details.append("Mood \(mood.moodScore)/5 • energy \(mood.energyScore)/5")
        }
        if let sleep = checkIn.sleep {
            details.append("Sleep \(sleep.durationHours.formatted()) h")
        }
        if let nutrition = checkIn.nutrition {
            let summary = "Nutrition \(nutrition.caloriesKcal) kcal • "
                + "\(nutrition.proteinGrams.formatted()) g protein"
            details.append(summary)
        }
        return details.isEmpty ? "Daily check-in" : details.joined(separator: " • ")
    }

    private func decode<Value: Decodable>(_ record: PortableBackup.Record, as type: Value.Type) -> Value? {
        guard
            let payload = record.fields["payload"],
            let data = Data(base64Encoded: payload)
        else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(type, from: data)
        } catch {
            return nil
        }
    }
}
