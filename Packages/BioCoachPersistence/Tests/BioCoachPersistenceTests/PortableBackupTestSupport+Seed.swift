import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

private struct PortableBackupLogFixture {
    let waterLog: WaterIntakeLog
    let supplementLog: SupplementIntakeLog
    let supplementSchedule: SupplementSchedule
    let photoID: UUID
    let reading: BodyMeasurementReading
    let selectedReading: BodyMeasurementReading
    let measurementSchedule: MeasurementCheckInSchedule
    let measurementSelection: MeasurementReadingSelection
}

private struct PortableBackupMeasurementFixture {
    let reading: BodyMeasurementReading
    let selectedReading: BodyMeasurementReading
    let schedule: MeasurementCheckInSchedule
    let selection: MeasurementReadingSelection
}

extension PortableBackupTestSupport {
    func seedSource(_ source: Stores) async throws -> Fixture {
        let session = try session(id: fixedID(1), startedAt: day, loadKg: 80)
        try await source.workouts.upsert(session)
        try await seedImportedHealthRecord(source)
        let (activity, planChange) = try await seedActivityPlan(source)
        try await source.intake.save("Strength", for: .goals, profileID: "primary")
        try await seedTrainingPlan(source)
        let starterWeek = try await seedPlans(source)
        let logs = try await seedUserLogs(source)
        let manualDailyCheckIn = try await seedManualDailyCheckIn(source)
        try await seedSensitiveSettings(source)
        return Fixture(
            session: session,
            activity: activity,
            planChange: planChange,
            starterWeek: starterWeek,
            waterLog: logs.waterLog,
            supplementLog: logs.supplementLog,
            supplementSchedule: logs.supplementSchedule,
            photoID: logs.photoID,
            reading: logs.reading,
            selectedReading: logs.selectedReading,
            measurementSchedule: logs.measurementSchedule,
            measurementSelection: logs.measurementSelection,
            manualDailyCheckIn: manualDailyCheckIn
        )
    }

    private func seedManualDailyCheckIn(_ source: Stores) async throws -> DailyHealthSnapshot {
        let manual = try manualCheckInWithImportedFields()
        let fitatuOnly = fitatuOnlyDailySnapshot()
        try await source.healthSnapshots.upsert(manual)
        try await source.healthSnapshots.upsert(fitatuOnly)
        return manual
    }

    private func manualCheckInWithImportedFields() throws -> DailyHealthSnapshot {
        let importedSet = try ExerciseSetLog(
            exerciseName: "HealthKit-only row",
            loadKg: 60,
            reps: 8,
            rir: 3,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        let importedWorkout = WorkoutSession(
            id: fixedID(15),
            startedAt: day,
            durationMinutes: 25,
            sets: [importedSet],
            source: .appleHealth
        )
        let importedActivity = ImportedActivity(
            id: fixedID(16),
            activityKind: .gym,
            startedAt: day,
            durationMinutes: 25,
            source: .appleHealth
        )
        return DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 8400,
            activeEnergyKcal: 420,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 22.75),
            nutrition: DailyNutrition(
                caloriesKcal: 2200,
                proteinGrams: 150,
                carbsGrams: 240,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .manualEntry
            ),
            mood: MoodCheckIn(moodScore: 4, energyScore: 3, stressScore: 2),
            workouts: [importedWorkout],
            importedActivities: [importedActivity],
            heart: HeartMetrics(restingHeartRateBpm: 62, hrvMilliseconds: 48),
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }

    private func fitatuOnlyDailySnapshot() -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "2025-10-10",
            day: day + 86400,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 1800,
                proteinGrams: 130,
                carbsGrams: 200,
                fatGrams: 60,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuViaHealthKit
            )
        )
    }

    private func seedActivityPlan(_ source: Stores) async throws
        -> (PlannedActivityBlock, ActivityPlanChange)
    {
        let activity = PlannedActivityBlock(
            id: fixedID(2),
            activityKind: .gym,
            startDate: day + 10000,
            endDate: day + 13600,
            calendarEventId: "external-calendar-event-private",
            targetCalendarId: "external-calendar-private",
            reservationKey: "external-reservation-private",
            createdAt: day
        )
        try await source.plans.insert(activity)
        let updatedActivity = PlannedActivityBlock(
            id: activity.id,
            activityKind: activity.activityKind,
            startDate: activity.startDate + 900,
            endDate: activity.endDate + 900,
            createdAt: activity.createdAt
        )
        let planChange = ActivityPlanChange(
            id: fixedID(11),
            planID: activity.id,
            before: activity,
            after: updatedActivity,
            reason: "Moved by user",
            changedAt: day + 10
        )
        _ = try await source.plans.apply(planChange)
        return (updatedActivity, planChange)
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

    private func seedUserLogs(_ source: Stores) async throws -> PortableBackupLogFixture {
        try await source.wellness.saveWaterRoutine(WaterRoutine(bottleAmountMillilitres: 500))
        let waterLog = try WaterIntakeLog(
            id: fixedID(3),
            amountMillilitres: 500,
            loggedAt: day,
            entryKind: .configuredBottle
        )
        try await source.wellness.restoreWaterLog(waterLog)
        let supplementSchedule = try SupplementSchedule(
            id: fixedID(13),
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 540
        )
        try await source.wellness.saveSupplementSchedule(supplementSchedule)
        let supplementLog = try SupplementIntakeLog(
            id: fixedID(14),
            scheduleID: supplementSchedule.id,
            scheduleName: supplementSchedule.name,
            amount: supplementSchedule.amount,
            unit: supplementSchedule.unit,
            loggedAt: day
        )
        try await source.wellness.restoreSupplementLog(supplementLog)
        let photoID = fixedID(4)
        let measurements = try await seedMeasurements(source, photoID: photoID)
        return PortableBackupLogFixture(
            waterLog: waterLog,
            supplementLog: supplementLog,
            supplementSchedule: supplementSchedule,
            photoID: photoID,
            reading: measurements.reading,
            selectedReading: measurements.selectedReading,
            measurementSchedule: measurements.schedule,
            measurementSelection: measurements.selection
        )
    }

    private func seedMeasurements(
        _ source: Stores,
        photoID: UUID
    ) async throws -> PortableBackupMeasurementFixture {
        let checkInID = fixedID(5)
        let schedule = try MeasurementCheckInSchedule(weekdays: [2, 5], minuteOfDay: 510)
        try await source.measurements.saveSchedule(schedule)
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
        let selectedReading = try BodyMeasurementReading(
            id: fixedID(12),
            checkInID: checkInID,
            kind: .weight,
            value: 70.5,
            recordedAt: day + 10,
            source: .manualEntry
        )
        try await source.measurements.save(MeasurementCheckIn(
            id: checkInID,
            scheduledAt: day,
            readings: [reading, selectedReading],
            progressPhotoIDs: [photoID],
            completedAt: day
        ))
        try await source.measurements.select(selectedReading.id, for: checkInID, kind: .weight)
        let selection = MeasurementReadingSelection(
            checkInID: checkInID,
            kind: .weight,
            readingID: selectedReading.id
        )
        return PortableBackupMeasurementFixture(
            reading: reading,
            selectedReading: selectedReading,
            schedule: schedule,
            selection: selection
        )
    }

    private func seedTrainingPlan(_ stores: Stores) async throws {
        let machine = GymMachineProfile(
            id: "machine-1",
            name: "Cable tower",
            exerciseName: "Cable row",
            movementGroup: .pull,
            photoData: Data([7, 8, 9])
        )
        let venue = TrainingVenueProfile(
            id: "gym-1",
            name: "Local gym",
            equipment: ["Cable"],
            machines: [machine]
        )
        let membership = GymMembershipProfile(
            id: "membership-1",
            name: "Local gym plan",
            monthlyFee: 35,
            currencyCode: "USD"
        )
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
            preferences: TrainingVenuePreferences(
                memberships: [membership],
                venues: [venue],
                defaultMembershipID: membership.id,
                defaultVenueID: venue.id,
                explorationFrequencySessions: 3,
                suggestsTrials: true,
                adaptsToVenueEquipment: false,
                exerciseLibrary: [exercise],
                preferredDemoSources: ["trusted-demo-channel"]
            )
        ))
    }

    private func seedSensitiveSettings(_ stores: Stores) async throws {
        let defaults = try #require(UserDefaults(suiteName: stores.suiteName))
        defaults.set("provider-secret-value", forKey: "provider.apiKey")
        defaults.set("permission-grant", forKey: "external.permission")
        defaults.set(true, forKey: "biocoach.recovery.discreetPreview")
        defaults.set(22, forKey: "biocoach.recovery.quietStart")
        try await stores.userSettings.setInteger(540, forKey: "biocoach.calendar.workdayStartMinute")
    }
}
