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
        return try PortableBackup(records: records)
    }
}

private extension PortableBackupRepository {
    func appendProfileAndSettings(
        to records: inout [PortableBackup.Record],
        at timestamp: Date
    ) async throws {
        let draft = try await intake.load(profileID: "primary")
        if IntakeQuestion.allCases.contains(where: { draft.answer(for: $0) != nil }) {
            try records.append(record("primary", .profile, revision: 0, updatedAt: timestamp, payload: draft))
        }

        if let savedPlan = try await trainingPlan.load() {
            let safePlan = copy(savedPlan, venuePreferences: nil)
            try records.append(record(
                "training-plan",
                .settings,
                revision: 0,
                updatedAt: timestamp,
                payload: safePlan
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
                payload: portable(plan)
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

    func appendGymRecords(
        _ preferences: TrainingVenuePreferences,
        to records: inout [PortableBackup.Record],
        at timestamp: Date,
        includeExercisePhotos: Bool
    ) throws {
        for membership in preferences.memberships {
            try records.append(record(
                "membership:\(membership.id)",
                .gyms,
                revision: 0,
                updatedAt: timestamp,
                payload: membership
            ))
        }
        for venue in preferences.venues {
            try records.append(record(
                "venue:\(venue.id)",
                .gyms,
                revision: 0,
                updatedAt: timestamp,
                payload: portable(venue)
            ))
            try appendMachineRecords(
                venue,
                to: &records,
                at: timestamp,
                includeExercisePhotos: includeExercisePhotos
            )
        }
        for exercise in preferences.exerciseLibrary ?? [] {
            try records.append(record(
                exercise.id,
                .exercises,
                revision: 0,
                updatedAt: timestamp,
                payload: exercise
            ))
        }
    }

    func appendMachineRecords(
        _ venue: TrainingVenueProfile,
        to records: inout [PortableBackup.Record],
        at timestamp: Date,
        includeExercisePhotos: Bool
    ) throws {
        for sourceMachine in venue.machines ?? [] {
            let machine = portable(sourceMachine)
            try records.append(record(
                "\(venue.id):\(machine.id)",
                .equipment,
                revision: 0,
                updatedAt: timestamp,
                payload: PortableMachine(venueID: venue.id, machine: machine)
            ))
            guard includeExercisePhotos, let data = sourceMachine.photoData else { continue }
            let reference = PortableMachinePhotoReference(venueID: venue.id, machineID: machine.id)
            try records.append(record(
                "machine-photo:\(venue.id):\(machine.id)",
                .equipment,
                revision: 0,
                updatedAt: timestamp,
                payload: reference,
                photos: [.exercise: data]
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

    func appendMeasurementRecords(
        to records: inout [PortableBackup.Record],
        at timestamp: Date,
        includeProgressPhotos: Bool
    ) async throws {
        let snapshot = try await measurements.snapshot()
        for checkIn in snapshot.checkIns {
            let readings = checkIn.readings.filter { $0.source == .manualEntry }
            guard
                !readings.isEmpty || checkIn.skippedPhoto || includeProgressPhotos && !checkIn
                    .progressPhotoIDs.isEmpty
            else { continue }
            let portableCheckIn = MeasurementCheckIn(
                id: checkIn.id,
                scheduledAt: checkIn.scheduledAt,
                readings: readings,
                progressPhotoIDs: [],
                skippedPhoto: checkIn.skippedPhoto,
                completedAt: checkIn.completedAt
            )
            let updatedAt = checkIn.completedAt ?? checkIn.scheduledAt
            try records.append(record(
                "measurement:\(checkIn.id.uuidString)",
                .logs,
                revision: Self.revision(updatedAt),
                updatedAt: updatedAt,
                payload: portableCheckIn
            ))
            if includeProgressPhotos {
                try await appendProgressPhotos(checkIn, to: &records, at: timestamp)
            }
        }
    }

    func appendProgressPhotos(
        _ checkIn: MeasurementCheckIn,
        to records: inout [PortableBackup.Record],
        at timestamp: Date
    ) async throws {
        for photoID in checkIn.progressPhotoIDs {
            let data = try await progressPhotos.load(photoID)
            let reference = PortableProgressPhotoReference(
                checkInID: checkIn.id,
                photoID: photoID,
                capturedAt: checkIn.scheduledAt
            )
            try records.append(record(
                "progress-photo:\(photoID.uuidString)",
                .logs,
                revision: 0,
                updatedAt: timestamp,
                payload: reference,
                photos: [.progress: data]
            ))
        }
    }

    func portable(_ plan: PlannedActivityBlock) -> PlannedActivityBlock {
        PlannedActivityBlock(
            id: plan.id,
            activityKind: plan.activityKind,
            startDate: plan.startDate,
            endDate: plan.endDate,
            createdAt: plan.createdAt,
            customCommitmentID: plan.customCommitmentID,
            customTitle: plan.customTitle,
            customCriteria: plan.customCriteria,
            customAvailabilityStartMinute: plan.customAvailabilityStartMinute,
            customAvailabilityEndMinute: plan.customAvailabilityEndMinute
        )
    }

    func portable(_ venue: TrainingVenueProfile) -> TrainingVenueProfile {
        TrainingVenueProfile(
            id: venue.id,
            name: venue.name,
            equipment: venue.equipment,
            equipmentCategory: venue.equipmentCategory,
            machines: [],
            swapPreferences: venue.swapPreferences ?? []
        )
    }

    func portable(_ machine: GymMachineProfile) -> GymMachineProfile {
        GymMachineProfile(
            id: machine.id,
            name: machine.name,
            description: machine.description,
            exerciseName: machine.exerciseName,
            exerciseID: machine.exerciseID,
            movementGroup: machine.movementGroup
        )
    }

    func isUserCreated(_ session: WorkoutSession) -> Bool {
        session.source == .manualEntry || session.source == .appleWatch
    }
}
