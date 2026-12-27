import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

extension PortableBackupTestSupport {
    func assertPhotoOptions(
        withPhotos: Data,
        withoutPhotos: Data,
        progressOnly: Data,
        equipmentOnly: Data
    ) throws {
        let withArchive = try PortableBackup.decode(withPhotos)
        let withoutArchive = try PortableBackup.decode(withoutPhotos)
        let progressArchive = try PortableBackup.decode(progressOnly)
        let equipmentArchive = try PortableBackup.decode(equipmentOnly)
        #expect(withArchive.records.contains { $0.photos[.progress] == Data([1, 2, 3]) })
        #expect(withArchive.records.contains { $0.photos[.exercise] == Data([7, 8, 9]) })
        #expect(withoutArchive.records.allSatisfy { $0.photos.isEmpty })
        #expect(progressArchive.records.contains { $0.photos[.progress] == Data([1, 2, 3]) })
        #expect(progressArchive.records.allSatisfy { $0.photos[.exercise] == nil })
        #expect(equipmentArchive.records.contains { $0.photos[.exercise] == Data([7, 8, 9]) })
        #expect(equipmentArchive.records.allSatisfy { $0.photos[.progress] == nil })
        #expect(withArchive.records.contains { $0.id == "daily-check-in:2025-10-09" })
        #expect(withArchive.records.filter { $0.id.hasPrefix("daily-check-in:") }.count == 1)
        let dailyRecord = try #require(withArchive.records.first { $0.id == "daily-check-in:2025-10-09" })
        let encodedPayload = try #require(dailyRecord.fields["payload"])
        let dailyPayload = try #require(Data(base64Encoded: encodedPayload))
        let dailyText = try #require(String(data: dailyPayload, encoding: .utf8))
        #expect(dailyText.contains("\"heart\"") == false)
        #expect(dailyText.contains("\"steps\"") == false)
        #expect(dailyText.contains("\"workouts\"") == false)
        #expect(dailyText.contains("\"importedActivities\"") == false)
        let text = try #require(String(bytes: withPhotos, encoding: .utf8))
        #expect(text.contains("provider-secret-value") == false)
        #expect(text.contains("provider.apiKey") == false)
        #expect(text.contains("permission-grant") == false)
        #expect(text.contains("external.permission") == false)
        #expect(text.contains("authorizationStatus") == false)
        #expect(text.contains("External private row") == false)
        #expect(text.contains("external-calendar-event-private") == false)
        #expect(text.contains("external-calendar-private") == false)
        #expect(text.contains("external-reservation-private") == false)
        #expect(text.contains("HealthKit-only row") == false)
        #expect(text.contains("fitatuViaHealthKit") == false)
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
        let planChanges = try await ActivityPlanRepository(file: stores.planFile).fetchChanges()
        #expect(planChanges.map(\.id) == [fixture.planChange.id])
        #expect(planChanges.first?.before.calendarEventId == nil)
        #expect(planChanges.first?.before.reservationKey == nil)
        #expect(planChanges.first?.after?.targetCalendarId == nil)
        let draft = try await IntakeDraftStore(file: stores.intakeFile).load(profileID: "primary")
        #expect(draft.answer(for: .goals) == "Strength")
        #expect(try await FileStarterWeekRepository(file: stores.starterWeekFile).load(profileID: "primary")
            == fixture.starterWeek)
        #expect(try await CoachPreferenceRepository(file: stores.coachPreferencesFile).fetch()
            .choices == [540])
        let routine = try await WellnessRoutineRepository(file: stores.wellnessFile).snapshot()
        #expect(routine.waterLogs == [fixture.waterLog])
        #expect(routine.supplementLogs == [fixture.supplementLog])
        #expect(routine.activeSupplementSchedule == fixture.supplementSchedule)
        try await assertMeasurementStores(stores, fixture: fixture)
        try await assertHealthCheckInStore(stores, fixture: fixture)
        try await assertTrainingStores(stores)
        #expect(await stores.userSettings.integer(forKey: "biocoach.calendar.workdayStartMinute") == 540)
        let defaults = try #require(UserDefaults(suiteName: stores.suiteName))
        #expect(defaults.object(forKey: "provider.apiKey") == nil)
        #expect(defaults.object(forKey: "external.permission") == nil)
        #expect(defaults.bool(forKey: "biocoach.recovery.discreetPreview"))
        #expect(defaults.integer(forKey: "biocoach.recovery.quietStart") == 22)
    }

    private func assertMeasurementStores(_ stores: Stores, fixture: Fixture) async throws {
        let measurements = try await MeasurementCheckInRepository(file: stores.measurementFile).snapshot()
        #expect(measurements.schedule == fixture.measurementSchedule)
        #expect(measurements.checkIns.first?.readings.map(\.id) == [
            fixture.reading.id,
            fixture.selectedReading.id,
        ])
        #expect(measurements.selections == [fixture.measurementSelection])
        #expect(measurements.selectedTrend(for: .weight) == [fixture.selectedReading])
        #expect(measurements.checkIns.first?.progressPhotoIDs == [fixture.photoID])
        #expect(try await stores.photos.load(fixture.photoID) == Data([1, 2, 3]))
    }

    private func assertHealthCheckInStore(_ stores: Stores, fixture: Fixture) async throws {
        let container = try SwiftDataHealthSnapshotRepository.makeFileContainer(at: stores.healthFile)
        let reopened = SwiftDataHealthSnapshotRepository(modelContainer: container)
        let snapshot = try await reopened.fetch(id: fixture.manualDailyCheckIn.id)
        #expect(snapshot?.mood == fixture.manualDailyCheckIn.mood)
        #expect(snapshot?.sleep == fixture.manualDailyCheckIn.sleep)
        #expect(snapshot?.nutrition == fixture.manualDailyCheckIn.nutrition)
        #expect(snapshot?.nutrition?.source == .manualEntry)
        #expect(snapshot?.steps == 0)
        #expect(snapshot?.activeEnergyKcal == 0)
        #expect(snapshot?.hasMeasuredSteps == false)
        #expect(snapshot?.heart == nil)
        #expect(snapshot?.workouts.isEmpty == true)
        #expect(snapshot?.importedActivities.isEmpty == true)
        #expect(try await reopened.fetch(id: "2025-10-10") == nil)
    }

    private func assertTrainingStores(_ stores: Stores) async throws {
        let savedPlan = try await FileTrainingPlanRepository(file: stores.trainingPlanFile).load()
        #expect(savedPlan?.monthlyFee == 40)
        #expect(savedPlan?.venuePreferences?.memberships.first?.id == "membership-1")
        #expect(savedPlan?.venuePreferences?.venues.first?.equipment == ["Cable"])
        #expect(savedPlan?.venuePreferences?.venues.first?.machines?.first?.photoData == Data([7, 8, 9]))
        #expect(savedPlan?.venuePreferences?.exerciseLibrary?.first?.id == "cable-row")
        #expect(savedPlan?.venuePreferences?.defaultMembershipID == "membership-1")
        #expect(savedPlan?.venuePreferences?.defaultVenueID == "gym-1")
        #expect(savedPlan?.venuePreferences?.explorationFrequencySessions == 3)
        #expect(savedPlan?.venuePreferences?.suggestsTrials == true)
        #expect(savedPlan?.venuePreferences?.adaptsToVenueEquipment == false)
        #expect(savedPlan?.venuePreferences?.preferredDemoSources == ["trusted-demo-channel"])
    }
}
