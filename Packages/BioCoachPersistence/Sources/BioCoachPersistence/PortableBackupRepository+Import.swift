import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    /// Applies each resolved record with one local repository write; repeating after interruption is safe.
    public func merge(_ backup: PortableBackup) async throws -> [PortableBackup.Conflict] {
        let local = try await exportBackup(includeProgressPhotos: true, includeExercisePhotos: true)
        let merged = try backup.merging(into: local.records)
        let localByID = Dictionary(uniqueKeysWithValues: local.records.map { (Self.key($0), $0) })
        let importedByID = Dictionary(uniqueKeysWithValues: backup.records.map { (Self.key($0), $0) })
        let planConflicts = try await overlappingPlanConflicts(
            in: backup.records,
            localRecords: localByID,
            excluding: Set(merged.conflicts.map(\.imported.id))
        )
        let overlappingIDs = Set(planConflicts.map(\.imported.id))
        for selected in merged.records.sorted(by: Self.importOrder)
            where localByID[Self.key(selected)] != selected
        {
            guard
                !overlappingIDs.contains(selected.id) || selected.category != .plans,
                importedByID[Self.key(selected)] != nil else { continue }
            try await apply(selected)
        }
        return merged.conflicts + planConflicts
    }

    public func useImportedVersion(of record: PortableBackup.Record) async throws {
        if
            record.category == .plans,
            !record.id.hasPrefix("starter-week:"),
            !record.id.hasPrefix("change:")
        {
            try await replaceOverlappingPlans(with: record)
            return
        }
        try await apply(record)
    }

    private func overlappingPlanConflicts(
        in records: [PortableBackup.Record],
        localRecords: [String: PortableBackup.Record],
        excluding resolvedIDs: Set<String>
    ) async throws -> [PortableBackup.Conflict] {
        let savedPlans = try await plans.fetchAll()
        var conflicts: [PortableBackup.Conflict] = []
        for imported in records where
            imported.category == .plans &&
            !imported.id.hasPrefix("starter-week:") &&
            !imported.id.hasPrefix("change:") &&
            !resolvedIDs.contains(imported.id)
        {
            let plan = try decode(imported, as: PlannedActivityBlock.self)
            guard let overlapping = savedPlans.first(where: {
                $0.id != plan.id && $0.startDate < plan.endDate && $0.endDate > plan.startDate
            }), let local = localRecords["plans:\(overlapping.id.uuidString)"] else { continue }
            conflicts.append(PortableBackup.Conflict(local: local, imported: imported))
        }
        return conflicts
    }

    private func replaceOverlappingPlans(with record: PortableBackup.Record) async throws {
        let imported = try decode(record, as: PlannedActivityBlock.self)
        guard imported.id.uuidString == record.id else { throw PortableBackupError.invalidRecord }
        try await plans.replaceOverlapping(with: portablePlan(imported))
    }

    private func apply(_ record: PortableBackup.Record) async throws {
        switch record.category {
        case .profile: try await applyProfile(record)
        case .settings: try await applySetting(record)
        case .plans: try await applyPlan(record)
        case .logs: try await applyLog(record)
        case .gyms:
            guard record.id.hasPrefix("membership:") || record.id.hasPrefix("venue:") else {
                throw PortableBackupError.invalidRecord
            }
            try await importGym(record)
        case .equipment:
            if record.id.hasPrefix("machine-photo:") {
                try await importMachinePhoto(record)
            } else if record.id.contains(":") {
                try await importMachine(record)
            } else {
                throw PortableBackupError.invalidRecord
            }
        case .exercises:
            try await importExercise(record)
        }
    }

    private func applyProfile(_ record: PortableBackup.Record) async throws {
        let draft = try decode(record, as: IntakeDraft.self)
        guard draft.profileID == record.id else { throw PortableBackupError.invalidRecord }
        try await intake.replace(draft)
    }

    private func applySetting(_ record: PortableBackup.Record) async throws {
        switch record.id {
        case "training-plan":
            let imported = try decode(record, as: TrainingPlanSnapshot.self)
            let currentPreferences = try await trainingPlan.load()?.venuePreferences
            try await trainingPlan.save(copy(imported, venuePreferences: currentPreferences))
        case "water-routine":
            try await wellness.saveWaterRoutine(decode(record, as: WaterRoutine.self))
        case "coach-preferences":
            let snapshot = try decode(record, as: CoachPreferenceSnapshot.self)
            guard snapshot.revision == record.revision else { throw PortableBackupError.invalidRecord }
            try await coachPreferences.restore(snapshot)
        case "measurement-schedule":
            try await applyMeasurementSchedule(record)
        case "venue-settings":
            try await applyVenueSettings(record)
        default:
            if record.id.hasPrefix("supplement-schedule:") {
                try await applySupplementSchedule(record)
            } else if record.id.hasPrefix("preference:") {
                try await applyPreference(record)
            } else {
                throw PortableBackupError.invalidRecord
            }
        }
    }

    private func applyMeasurementSchedule(_ record: PortableBackup.Record) async throws {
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

    private func applyVenueSettings(_ record: PortableBackup.Record) async throws {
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

    private func applySupplementSchedule(_ record: PortableBackup.Record) async throws {
        let schedule = try decode(record, as: SupplementSchedule.self)
        guard record.id == "supplement-schedule:\(schedule.id.uuidString)" else {
            throw PortableBackupError.invalidRecord
        }
        try await wellness.saveSupplementSchedule(schedule)
    }

    private func applyPreference(_ record: PortableBackup.Record) async throws {
        try await userSettings.restore(
            key: record.id.replacingOccurrences(of: "preference:", with: ""),
            value: decode(record, as: PortablePreference.self)
        )
    }

    private func applyPlan(_ record: PortableBackup.Record) async throws {
        if record.id.hasPrefix("starter-week:") {
            let profileID = String(record.id.dropFirst("starter-week:".count))
            let week = try decode(record, as: StarterWeek.self)
            guard !profileID.isEmpty else { throw PortableBackupError.invalidRecord }
            try await starterWeeks.save(week, profileID: profileID)
            return
        }
        if record.id.hasPrefix("change:") {
            let change = try decode(record, as: ActivityPlanChange.self)
            guard
                record.id == "change:\(change.id.uuidString)",
                change.before.id == change.planID,
                change.before.startDate < change.before.endDate,
                change.after == nil || change.after?.id == change.planID,
                change.after.map({ $0.startDate < $0.endDate }) ?? true,
                !change.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw PortableBackupError.invalidRecord }
            let portable = ActivityPlanChange(
                id: change.id,
                planID: change.planID,
                before: portablePlan(change.before),
                after: change.after.map(portablePlan),
                reason: change.reason,
                changedAt: change.changedAt,
                undoesChangeID: change.undoesChangeID
            )
            try await plans.mergeImportedChange(portable)
            return
        }
        let imported = try decode(record, as: PlannedActivityBlock.self)
        guard imported.id.uuidString == record.id else { throw PortableBackupError.invalidRecord }
        try await plans.insert(PlannedActivityBlock(
            id: imported.id,
            activityKind: imported.activityKind,
            startDate: imported.startDate,
            endDate: imported.endDate,
            createdAt: imported.createdAt,
            customCommitmentID: imported.customCommitmentID,
            customTitle: imported.customTitle,
            customCriteria: imported.customCriteria,
            customAvailabilityStartMinute: imported.customAvailabilityStartMinute,
            customAvailabilityEndMinute: imported.customAvailabilityEndMinute
        ))
    }

    private func applyLog(_ record: PortableBackup.Record) async throws {
        if record.id.hasPrefix("daily-check-in:") {
            try await applyDailyCheckIn(record)
        } else if record.id.hasPrefix("workout:") {
            try await applyWorkout(record)
        } else if record.id.hasPrefix("water:") {
            try await applyWaterLog(record)
        } else if record.id.hasPrefix("supplement:") {
            try await applySupplementLog(record)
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

    private func applyDailyCheckIn(_ record: PortableBackup.Record) async throws {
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

    private func applyWorkout(_ record: PortableBackup.Record) async throws {
        let session = try decode(record, as: WorkoutSession.self)
        guard
            record.id == "workout:\(session.id.uuidString)",
            session.source == .manualEntry || session.source == .appleWatch
        else { throw PortableBackupError.invalidRecord }
        try await workouts.upsert(session)
    }

    private func applyWaterLog(_ record: PortableBackup.Record) async throws {
        let log = try decode(record, as: WaterIntakeLog.self)
        guard record.id == "water:\(log.id.uuidString)", log.source == .manualEntry else {
            throw PortableBackupError.invalidRecord
        }
        try await wellness.restoreWaterLog(log)
    }

    private func applySupplementLog(_ record: PortableBackup.Record) async throws {
        let log = try decode(record, as: SupplementIntakeLog.self)
        guard record.id == "supplement:\(log.id.uuidString)", log.source == .manualEntry else {
            throw PortableBackupError.invalidRecord
        }
        try await wellness.restoreSupplementLog(log)
    }

    private func applyMeasurement(_ record: PortableBackup.Record) async throws {
        let checkIn = try decode(record, as: MeasurementCheckIn.self)
        guard
            record.id == "measurement:\(checkIn.id.uuidString)",
            checkIn.readings.allSatisfy({ $0.source == .manualEntry })
        else { throw PortableBackupError.invalidRecord }
        try await measurements.save(MeasurementCheckIn(
            id: checkIn.id,
            scheduledAt: checkIn.scheduledAt,
            readings: checkIn.readings,
            progressPhotoIDs: [],
            skippedPhoto: checkIn.skippedPhoto,
            completedAt: checkIn.completedAt
        ))
    }

    private func applyMeasurementSelection(_ record: PortableBackup.Record) async throws {
        let selection = try decode(record, as: MeasurementReadingSelection.self)
        let expectedID = "measurement-selection:\(selection.checkInID.uuidString):\(selection.kind.rawValue)"
        let snapshot = try await measurements.snapshot()
        guard
            record.id == expectedID,
            snapshot.checkIns.first(where: { $0.id == selection.checkInID })?.readings.contains(where: {
                $0.id == selection.readingID && $0.kind == selection.kind && $0.source == .manualEntry
            }) == true
        else { throw PortableBackupError.invalidRecord }
        try await measurements.select(selection.readingID, for: selection.checkInID, kind: selection.kind)
    }

    private func importProgressPhoto(_ record: PortableBackup.Record) async throws {
        guard let bytes = record.photos[.progress] else { return }
        let reference = try decode(record, as: PortableProgressPhotoReference.self)
        guard record.id == "progress-photo:\(reference.photoID.uuidString)" else {
            throw PortableBackupError.invalidRecord
        }
        let current = try await measurements.snapshot()
        guard let checkIn = current.checkIns.first(where: { $0.id == reference.checkInID }) else {
            throw PortableBackupError.invalidRecord
        }
        let photo = ProgressPhotoReference(
            id: reference.photoID,
            checkInID: reference.checkInID,
            capturedAt: reference.capturedAt
        )
        try await progressPhotos.save(bytes, as: photo)
        let updated = MeasurementCheckIn(
            id: checkIn.id,
            scheduledAt: checkIn.scheduledAt,
            readings: checkIn.readings,
            progressPhotoIDs: Array(Set(checkIn.progressPhotoIDs + [reference.photoID])).sorted {
                $0.uuidString < $1.uuidString
            },
            skippedPhoto: checkIn.skippedPhoto,
            completedAt: checkIn.completedAt
        )
        try await measurements.save(updated)
    }
}
