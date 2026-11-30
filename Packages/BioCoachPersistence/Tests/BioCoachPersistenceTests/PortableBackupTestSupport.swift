import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

struct PortableBackupTestSupport {
    let day: Date

    struct Fixture {
        let session: WorkoutSession
        let activity: PlannedActivityBlock
        let starterWeek: StarterWeek
        let waterLog: WaterIntakeLog
        let photoID: UUID
        let reading: BodyMeasurementReading
    }

    private struct LogFixture {
        let waterLog: WaterIntakeLog
        let photoID: UUID
        let reading: BodyMeasurementReading
    }

    struct Stores {
        let repository: PortableBackupRepository
        let workouts: FileWorkoutSessionRepository
        let plans: ActivityPlanRepository
        let trainingPlan: FileTrainingPlanRepository
        let starterWeeks: FileStarterWeekRepository
        let intake: IntakeDraftStore
        let coachPreferences: CoachPreferenceRepository
        let wellness: WellnessRoutineRepository
        let measurements: MeasurementCheckInRepository
        let photos: LocalProgressPhotoStore
        let userSettings: PortableUserSettingsStore
        let suiteName: String
        let workoutFile: URL
        let planFile: URL
        let trainingPlanFile: URL
        let starterWeekFile: URL
        let intakeFile: URL
        let coachPreferencesFile: URL
        let wellnessFile: URL
        let measurementFile: URL
    }

    private struct TestFiles {
        let workout: URL
        let plan: URL
        let trainingPlan: URL
        let starterWeek: URL
        let intake: URL
        let coachPreferences: URL
        let wellness: URL
        let measurements: URL
        let photos: URL
        let suiteName: String

        init(root: URL) throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            workout = root.appending(path: "workouts.json")
            plan = root.appending(path: "plans.json")
            trainingPlan = root.appending(path: "training-plan.json")
            starterWeek = root.appending(path: "starter-week.json")
            intake = root.appending(path: "intake.json")
            coachPreferences = root.appending(path: "coach-preferences.json")
            wellness = root.appending(path: "wellness.json")
            measurements = root.appending(path: "measurements.json")
            photos = root.appending(path: "photos", directoryHint: .isDirectory)
            suiteName = "PortableBackupTests.\(UUID().uuidString)"
        }
    }

    func seedSource(_ source: Stores) async throws -> Fixture {
        let session = try session(id: fixedID(1), startedAt: day, loadKg: 80)
        try await source.workouts.upsert(session)
        try await seedImportedHealthRecord(source)
        let activity = PlannedActivityBlock(
            id: fixedID(2),
            activityKind: .gym,
            startDate: day + 10000,
            endDate: day + 13600,
            calendarEventId: "external-calendar-event-private",
            targetCalendarId: "external-calendar-private",
            createdAt: day
        )
        try await source.plans.insert(activity)
        try await source.intake.save("Strength", for: .goals, profileID: "primary")
        try await seedTrainingPlan(source)
        let starterWeek = try await seedPlans(source)
        let logs = try await seedUserLogs(source)
        try await seedSensitiveSettings(source)
        return Fixture(
            session: session,
            activity: activity,
            starterWeek: starterWeek,
            waterLog: logs.waterLog,
            photoID: logs.photoID,
            reading: logs.reading
        )
    }

    private func seedImportedHealthRecord(_ stores: Stores) async throws {
        let set = try ExerciseSetLog(
            exerciseName: "External private row",
            loadKg: 40,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        let session = WorkoutSession(
            id: fixedID(8),
            startedAt: day,
            durationMinutes: 30,
            sets: [set],
            source: .appleHealth
        )
        try await stores.workouts.upsert(session)
    }

    private func seedPlans(_ source: Stores) async throws -> StarterWeek {
        let week = StarterWeek(sessions: [
            StarterWeekSession(
                id: 0,
                dayLabel: "Monday",
                focus: "Strength",
                exerciseName: "Squat",
                target: TrainingSetTarget(loadKg: 80, reps: 5, sets: 3)
            ),
        ])
        try await source.starterWeeks.save(week, profileID: "primary")
        _ = try await source.coachPreferences.recordChoice(minuteOfDay: 540)
        return week
    }

    private func seedUserLogs(_ source: Stores) async throws -> LogFixture {
        try await source.wellness.saveWaterRoutine(WaterRoutine(bottleAmountMillilitres: 500))
        let waterLog = try WaterIntakeLog(
            id: fixedID(3),
            amountMillilitres: 500,
            loggedAt: day,
            entryKind: .configuredBottle
        )
        try await source.wellness.restoreWaterLog(waterLog)
        let photoID = fixedID(4)
        let checkInID = fixedID(5)
        try await source.photos.save(
            Data([1, 2, 3]),
            as: ProgressPhotoReference(id: photoID, checkInID: checkInID, capturedAt: day)
        )
        let reading = try BodyMeasurementReading(
            id: fixedID(6),
            checkInID: checkInID,
            kind: .weight,
            value: 70,
            recordedAt: day,
            source: .manualEntry
        )
        let checkIn = MeasurementCheckIn(
            id: checkInID,
            scheduledAt: day,
            readings: [reading],
            progressPhotoIDs: [photoID],
            completedAt: day
        )
        try await source.measurements.save(checkIn)
        return LogFixture(
            waterLog: waterLog,
            photoID: photoID,
            reading: reading
        )
    }

    func seedTrainingPlan(_ stores: Stores) async throws {
        let machine = GymMachineProfile(
            id: "machine-1",
            name: "Cable tower",
            exerciseName: "Cable row",
            movementGroup: .pull,
            photoData: Data([7, 8, 9])
        )
        let venue = TrainingVenueProfile(id: "gym-1", name: "Local gym", machines: [machine])
        let exercise = TrainingExerciseDefinition(
            id: "cable-row",
            name: "Cable Row",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Cable"],
            cues: ["Brace"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .total,
            loadIncrementKg: 2.5
        )
        try await stores.trainingPlan.save(trainingSnapshot(
            preferences: TrainingVenuePreferences(venues: [venue], exerciseLibrary: [exercise])
        ))
    }

    func seedSensitiveSettings(_ stores: Stores) async throws {
        let defaults = try #require(UserDefaults(suiteName: stores.suiteName))
        defaults.set("provider-secret-value", forKey: "provider.apiKey")
        defaults.set("permission-grant", forKey: "external.permission")
        defaults.set(true, forKey: "biocoach.recovery.discreetPreview")
        defaults.set(22, forKey: "biocoach.recovery.quietStart")
        try await stores.userSettings.setInteger(540, forKey: "biocoach.calendar.workdayStartMinute")
    }

    func assertPhotoOptions(withPhotos: Data, withoutPhotos: Data) throws {
        let withArchive = try PortableBackup.decode(withPhotos)
        let withoutArchive = try PortableBackup.decode(withoutPhotos)
        #expect(withArchive.records.contains { $0.photos[.progress] == Data([1, 2, 3]) })
        #expect(withArchive.records.contains { $0.photos[.exercise] == Data([7, 8, 9]) })
        #expect(withoutArchive.records.allSatisfy { $0.photos.isEmpty })
        let text = try #require(String(bytes: withPhotos, encoding: .utf8))
        #expect(text.contains("provider-secret-value") == false)
        #expect(text.contains("provider.apiKey") == false)
        #expect(text.contains("permission-grant") == false)
        #expect(text.contains("external.permission") == false)
        #expect(text.contains("authorizationStatus") == false)
        #expect(text.contains("External private row") == false)
        #expect(text.contains("external-calendar-event-private") == false)
        #expect(text.contains("external-calendar-private") == false)
    }

    func assertReopenedStores(
        _ stores: Stores,
        fixture: Fixture,
        newerLocal: WorkoutSession
    ) async throws {
        #expect(try await FileWorkoutSessionRepository(file: stores.workoutFile).fetchAll() == [newerLocal])
        let reopenedPlans = try await ActivityPlanRepository(file: stores.planFile).fetchAll()
        #expect(reopenedPlans.first?.id == fixture.activity.id)
        #expect(reopenedPlans.first?.calendarEventId == nil)
        #expect(reopenedPlans.first?.targetCalendarId == nil)
        let draft = try await IntakeDraftStore(file: stores.intakeFile).load(profileID: "primary")
        #expect(draft.answer(for: .goals) == "Strength")
        #expect(try await FileStarterWeekRepository(file: stores.starterWeekFile).load(profileID: "primary")
            == fixture.starterWeek)
        #expect(try await CoachPreferenceRepository(file: stores.coachPreferencesFile).fetch()
            .choices == [540])
        let routine = try await WellnessRoutineRepository(file: stores.wellnessFile).snapshot()
        #expect(routine.waterLogs == [fixture.waterLog])
        let measurements = try await MeasurementCheckInRepository(file: stores.measurementFile).snapshot()
        #expect(measurements.checkIns.first?.readings == [fixture.reading])
        #expect(measurements.checkIns.first?.progressPhotoIDs == [fixture.photoID])
        #expect(try await stores.photos.load(fixture.photoID) == Data([1, 2, 3]))
        let savedPlan = try await FileTrainingPlanRepository(file: stores.trainingPlanFile).load()
        #expect(savedPlan?.venuePreferences?.venues.first?.machines?.first?.photoData == Data([7, 8, 9]))
        #expect(await stores.userSettings.integer(forKey: "biocoach.calendar.workdayStartMinute") == 540)
        let defaults = try #require(UserDefaults(suiteName: stores.suiteName))
        #expect(defaults.object(forKey: "provider.apiKey") == nil)
        #expect(defaults.object(forKey: "external.permission") == nil)
        #expect(defaults.bool(forKey: "biocoach.recovery.discreetPreview"))
        #expect(defaults.integer(forKey: "biocoach.recovery.quietStart") == 22)
    }
}

extension PortableBackupTestSupport {
    func makeRepository(at root: URL) async throws -> Stores {
        let files = try TestFiles(root: root)
        let workouts = FileWorkoutSessionRepository(file: files.workout)
        let plans = ActivityPlanRepository(file: files.plan)
        let trainingPlan = FileTrainingPlanRepository(file: files.trainingPlan)
        let starterWeeks = FileStarterWeekRepository(file: files.starterWeek)
        let intake = IntakeDraftStore(file: files.intake)
        let coachPreferences = CoachPreferenceRepository(file: files.coachPreferences)
        let wellness = WellnessRoutineRepository(file: files.wellness)
        let measurements = MeasurementCheckInRepository(file: files.measurements)
        let photos = LocalProgressPhotoStore(directory: files.photos)
        let userSettings = PortableUserSettingsStore(suiteName: files.suiteName)
        let repository = PortableBackupRepository(
            workouts: workouts,
            plans: plans,
            trainingPlan: trainingPlan,
            starterWeeks: starterWeeks,
            intake: intake,
            coachPreferences: coachPreferences,
            wellness: wellness,
            measurements: measurements,
            progressPhotos: photos,
            userSettings: userSettings
        )
        return Stores(
            repository: repository,
            workouts: workouts,
            plans: plans,
            trainingPlan: trainingPlan,
            starterWeeks: starterWeeks,
            intake: intake,
            coachPreferences: coachPreferences,
            wellness: wellness,
            measurements: measurements,
            photos: photos,
            userSettings: userSettings,
            suiteName: files.suiteName,
            workoutFile: files.workout,
            planFile: files.plan,
            trainingPlanFile: files.trainingPlan,
            starterWeekFile: files.starterWeek,
            intakeFile: files.intake,
            coachPreferencesFile: files.coachPreferences,
            wellnessFile: files.wellness,
            measurementFile: files.measurements
        )
    }

    func makeTemporaryDirectory(prefix: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "\(prefix)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    func session(id: UUID, startedAt: Date, loadKg: Double) throws -> WorkoutSession {
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: loadKg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        return WorkoutSession(id: id, startedAt: startedAt, durationMinutes: 40, sets: [set])
    }

    func trainingSnapshot(preferences: TrainingVenuePreferences) -> TrainingPlanSnapshot {
        TrainingPlanSnapshot(
            lastSessionID: nil,
            historyRevision: nil,
            feedback: .neutral,
            recommendation: nil,
            isSuggestionKept: false,
            monthlyFee: 40,
            venuePreferences: preferences
        )
    }

    func fixedID(_ lastByte: UInt8) -> UUID {
        UUID(uuid: (88, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, lastByte))
    }
}
