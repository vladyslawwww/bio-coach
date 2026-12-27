import BioCoachDomain
import Foundation
import Testing

@Suite("BioCoachDomain Invariants")
struct BioCoachDomainTests {
    @Test("AC-1 keeps partial nutrition fields distinguishable from reported zero values")
    func partialNutritionEvidence() {
        let nutrition = DailyNutrition(
            caloriesKcal: 0,
            proteinGrams: 42,
            carbsGrams: 0,
            fatGrams: 0,
            targetCaloriesKcal: 2000,
            targetProteinGrams: 140,
            reportedFields: [.protein]
        )

        #expect(!nutrition.isComplete)
        #expect(nutrition.reportedFields == [.protein])
    }

    @Test("AC-DOM-1: ExerciseSetLog validates bounds and supports 0kg bodyweight and 1-rep sets")
    func validatesSetLogBoundsAndEdgeCases() throws {
        let bodyweightOneRep = try ExerciseSetLog(
            exerciseName: "Weighted Dip",
            loadKg: 0,
            reps: 1,
            rir: 3,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        #expect(bodyweightOneRep.stimulusQuality == 1.0)
        #expect(bodyweightOneRep.estimatedOneRepMaxKg == 0)

        let heavySingle = try ExerciseSetLog(
            exerciseName: "Deadlift",
            loadKg: 140,
            reps: 1,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
        #expect(heavySingle.estimatedOneRepMaxKg == 140)

        let lightWarmup = try ExerciseSetLog(
            exerciseName: "Deadlift",
            loadKg: 60,
            reps: 8,
            rir: 5,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        #expect(lightWarmup.stimulusQuality < bodyweightOneRep.stimulusQuality)
    }

    @Test("AC-DOM-1B: ExerciseSetLog rejects empty names and out-of-range RIR")
    func rejectsInvalidSetInputs() {
        #expect(throws: DomainValidationError.emptyExerciseName) {
            _ = try ExerciseSetLog(
                exerciseName: "   ",
                loadKg: 20,
                reps: 8,
                rir: 2,
                mindMuscleConnection: 4,
                perceivedTension: 4
            )
        }
        #expect(throws: DomainValidationError.outOfRange(field: "rir", value: -1, min: 0, max: 10)) {
            _ = try ExerciseSetLog(
                exerciseName: "Squat",
                loadKg: 100,
                reps: 5,
                rir: -1,
                mindMuscleConnection: 4,
                perceivedTension: 5
            )
        }
    }

    @Test("AC-DOM-2: WorkoutSession averages stimulus quality across multiple sets")
    func averagesStimulusAcrossMultipleSets() throws {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let hardSet = try ExerciseSetLog(
            exerciseName: "Incline Press",
            loadKg: 32,
            reps: 10,
            rir: 1,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        let moderateSet = try ExerciseSetLog(
            exerciseName: "Incline Press",
            loadKg: 24,
            reps: 12,
            rir: 5,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        let session = WorkoutSession(startedAt: day, durationMinutes: 45, sets: [hardSet, moderateSet])
        #expect(session.averageStimulusQuality > 0.65)
        #expect(session.averageStimulusQuality < 0.85)
    }

    @Test("AC-DOM-3: GymMembershipROI computes cost per visit and handles zero visits safely")
    func gymROICalculation() {
        let zeroVisits = GymMembershipROI(monthlyFee: 200, currencyCode: "PLN", visitsInPeriod: 0)
        #expect(zeroVisits.costPerVisit == nil)

        let activeMonth = GymMembershipROI(monthlyFee: 200, currencyCode: "PLN", visitsInPeriod: 16)
        #expect(activeMonth.costPerVisit == 12.5)
    }

    @Test("AC-DOM-4: CoachPillarScores clamps out-of-range values to 0...100")
    func pillarScoreClamping() {
        let scores = CoachPillarScores(
            physique: 120,
            longevity: -5,
            strength: 80,
            consistency: 75,
            readiness: 60
        )
        #expect(scores.physique == 100)
        #expect(scores.longevity == 0)
        #expect((0 ... 100).contains(scores.overall))
    }

    @Test("AC-DOM-5: HeartMetrics validates non-negative values and falls back to sleep heart metrics")
    func heartMetricsValidationAndCompatibility() {
        let heart = HeartMetrics(restingHeartRateBpm: 54.0, hrvMilliseconds: 68.0)
        #expect(heart.restingHeartRateBpm == 54.0)
        #expect(heart.hrvMilliseconds == 68.0)

        let clamped = HeartMetrics(restingHeartRateBpm: -10.0, hrvMilliseconds: -5.0)
        #expect(clamped.restingHeartRateBpm == 0.0)
        #expect(clamped.hrvMilliseconds == 0.0)

        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let sleepOnly = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 8000,
            activeEnergyKcal: 450,
            sleep: SleepRecord(
                durationHours: 7.5,
                bedtimeHour24: 22.5,
                restingHeartRateBpm: 58.0,
                hrvMilliseconds: 61.0
            )
        )
        #expect(sleepOnly.restingHeartRateBpm == 58.0)
        #expect(sleepOnly.hrvMilliseconds == 61.0)

        let partialHeart = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 8000,
            activeEnergyKcal: 450,
            sleep: sleepOnly.sleep,
            heart: HeartMetrics(restingHeartRateBpm: 54.0, hrvMilliseconds: nil)
        )
        #expect(partialHeart.restingHeartRateBpm == 54.0)
        #expect(partialHeart.hrvMilliseconds == 61.0)
    }

    @Test("AC-DOM-5B: DailyHealthSnapshot preserves missing vs measured zero and formats timezone day IDs")
    func missingVsMeasuredZeroAndLocalDayIdentifier() throws {
        let instant = Date(timeIntervalSince1970: 1_760_068_800) // 2025-10-10 04:00:00 UTC

        var laCalendar = Calendar(identifier: .gregorian)
        laCalendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        var tokyoCalendar = Calendar(identifier: .gregorian)
        tokyoCalendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))

        #expect(DailyHealthSnapshot.dayIdentifier(for: instant, calendar: laCalendar) == "2025-10-09")
        #expect(DailyHealthSnapshot.dayIdentifier(for: instant, calendar: tokyoCalendar) == "2025-10-10")

        let defaultZeroSnapshot = DailyHealthSnapshot(
            id: "2025-10-09",
            day: instant,
            steps: 0,
            activeEnergyKcal: 0
        )
        #expect(defaultZeroSnapshot.measuredSteps == nil)
        #expect(defaultZeroSnapshot.measuredActiveEnergyKcal == nil)

        let measuredZero = DailyHealthSnapshot(
            id: "2025-10-09",
            day: instant,
            steps: 0,
            activeEnergyKcal: 0,
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
        #expect(measuredZero.measuredSteps == 0)
        #expect(measuredZero.measuredActiveEnergyKcal == 0)

        let encoded = try JSONEncoder().encode(measuredZero)
        let decoded = try JSONDecoder().decode(DailyHealthSnapshot.self, from: encoded)
        #expect(decoded.measuredSteps == 0)
        #expect(decoded.measuredActiveEnergyKcal == 0)

        let legacyJSON = Data(
            """
            {"id":"2025-10-09","day":1760068800,"steps":0,"activeEnergyKcal":0,"workouts":[]}
            """.utf8
        )
        let legacyDecoded = try JSONDecoder().decode(DailyHealthSnapshot.self, from: legacyJSON)
        #expect(legacyDecoded.measuredSteps == nil)
        #expect(legacyDecoded.measuredActiveEnergyKcal == nil)
    }

    @Test("AC-DOM-6: ExerciseSetLog stimulusQuality treats RIR 0...3 as maximal 1.0 factor")
    func stimulusQualityRIRBoundary() throws {
        let setRIR2 = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        let setRIR3 = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 3,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        let setRIR4 = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 4,
            mindMuscleConnection: 5,
            perceivedTension: 5
        )
        #expect(setRIR2.stimulusQuality == 1.0)
        #expect(setRIR3.stimulusQuality == 1.0)
        #expect(setRIR4.stimulusQuality < 1.0)
    }
}

extension BioCoachDomainTests {
    @Test("AC-1 groups useful recovery actions and suppresses an expired nudge")
    func recoveryReminderGroupsUsefulActions() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let actions = try [
            RecoveryReminderAction(
                id: "walk",
                title: "Take a walk",
                priority: 1,
                usefulUntil: now.addingTimeInterval(3600)
            ),
            RecoveryReminderAction(
                id: "water",
                title: "Log water",
                priority: 2,
                usefulUntil: now.addingTimeInterval(7200)
            ),
        ]
        let result = RecoveryReminderPolicy.schedule(
            actions: actions,
            now: now,
            quietHours: nil,
            snoozedUntil: nil,
            calendar: calendar
        )
        #expect(result?.actionIDs == ["walk", "water"])
        #expect(RecoveryReminderPolicy.schedule(
            actions: [],
            now: now,
            quietHours: nil,
            snoozedUntil: nil,
            calendar: calendar
        ) == nil)
    }

    @Test("AC-1 holds quiet-hour reminders only while at least one action remains useful")
    func recoveryReminderRespectsQuietHours() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = Date(timeIntervalSince1970: 1_800_043_200)
        let snooze = Date(timeIntervalSince1970: 1_800_054_000)
        let action = try RecoveryReminderAction(
            id: "walk",
            title: "Take a walk",
            priority: 1,
            usefulUntil: now.addingTimeInterval(12 * 3600)
        )
        let quiet = RecoveryQuietHours(startHour: 22, endHour: 7)
        let result = RecoveryReminderPolicy.schedule(
            actions: [action],
            now: now,
            quietHours: quiet,
            snoozedUntil: snooze,
            calendar: calendar
        )
        #expect(result?.fireDate == calendar.date(from: DateComponents(
            year: 2027,
            month: 1,
            day: 16,
            hour: 7
        )))
        #expect(result?.actionIDs == ["walk"])

        let expiresBeforeQuietEnds = try RecoveryReminderAction(
            id: "nutrition",
            title: "Review nutrition evidence",
            priority: 1,
            usefulUntil: now.addingTimeInterval(6 * 3600)
        )
        let expired = RecoveryReminderPolicy.schedule(
            actions: [expiresBeforeQuietEnds],
            now: now,
            quietHours: quiet,
            snoozedUntil: snooze,
            calendar: calendar
        )
        #expect(expired == nil)
    }

    @Test("AC-1 permits only one follow-up for incomplete evidence")
    func recoveryReminderFollowUpIsSingle() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let pending = try RecoveryReminderAction(
            id: "nutrition",
            title: "Confirm nutrition",
            priority: 1,
            usefulUntil: now.addingTimeInterval(3600),
            needsFollowUp: true
        )
        let sent = try RecoveryReminderAction(
            id: "sleep",
            title: "Complete sleep log",
            priority: 2,
            usefulUntil: now.addingTimeInterval(3600),
            needsFollowUp: true,
            followUpSent: true
        )
        let followUp = RecoveryReminderPolicy.schedule(
            actions: [pending, sent],
            now: now,
            quietHours: nil,
            snoozedUntil: nil,
            calendar: Calendar(identifier: .gregorian),
            followUp: true
        )
        #expect(followUp?.actionIDs == ["nutrition"])
        #expect(followUp?.isFollowUp == true)
    }

    @Test("AC-1 discreet preview omits action and health details")
    func recoveryReminderPreviewPrivacy() {
        let visible = RecoveryReminderPreview(actionCount: 2, discreet: false)
        let discreet = RecoveryReminderPreview(actionCount: 2, discreet: true)
        #expect(visible.body.contains("2 recovery actions"))
        #expect(discreet.body == "You have a Bio-Coach reminder.")
    }
}
