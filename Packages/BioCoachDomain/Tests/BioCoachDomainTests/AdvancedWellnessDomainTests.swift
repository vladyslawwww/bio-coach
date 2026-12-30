import BioCoachDomain
import Foundation
import Testing

@Suite("Advanced Wellness & Biometrics Domain Models")
struct AdvancedWellnessDomainTests {
    @Test("Beverage kinds compute accurate effective hydration millilitres")
    func beverageHydrationFactors() throws {
        let timestamp = Date(timeIntervalSince1970: 1_735_300_000)
        let water = try WaterIntakeLog(
            amountMillilitres: 500,
            beverageKind: .water,
            loggedAt: timestamp,
            entryKind: .customAmount
        )
        let coffee = try WaterIntakeLog(
            amountMillilitres: 250,
            beverageKind: .coffee,
            loggedAt: timestamp,
            entryKind: .customAmount
        )
        let electrolytes = try WaterIntakeLog(
            amountMillilitres: 500,
            beverageKind: .electrolytes,
            loggedAt: timestamp,
            entryKind: .customAmount
        )
        #expect(water.effectiveHydrationMillilitres == 500)
        #expect(coffee.effectiveHydrationMillilitres == 200)
        #expect(electrolytes.effectiveHydrationMillilitres == 550)
        #expect(BeverageKind.tea.hydrationPercent == 95)
        #expect(BeverageKind.water.effectiveMillilitres(rawAmount: 0) == 0)
    }

    @Test("Legacy JSON without beverageKind, dailyGoal, timingSlot, or mood tags decodes cleanly")
    func legacyBackwardCompatibleDecoding() throws {
        let waterJSON = """
        {"id":"11111111-1111-1111-1111-111111111111","amountMillilitres":300,
        "loggedAt":0,"source":"manualEntry","entryKind":"customAmount"}
        """
        let decodedWater = try JSONDecoder().decode(WaterIntakeLog.self, from: Data(waterJSON.utf8))
        #expect(decodedWater.beverageKind == .water)
        #expect(decodedWater.effectiveHydrationMillilitres == 300)

        let routineJSON = #"{"bottleAmountMillilitres":600}"#
        let decodedRoutine = try JSONDecoder().decode(WaterRoutine.self, from: Data(routineJSON.utf8))
        #expect(decodedRoutine.dailyGoalMillilitres == 2500)

        let suppJSON = """
        {"id":"22222222-2222-2222-2222-222222222222","name":"Magnesium",
        "amount":"400","unit":"mg","scheduledMinuteOfDay":1290}
        """
        let decodedSupp = try JSONDecoder().decode(SupplementSchedule.self, from: Data(suppJSON.utf8))
        #expect(decodedSupp.timingSlot == .evening)
        #expect(decodedSupp.notes == nil)

        let moodJSON = #"{"moodScore":4,"energyScore":3,"stressScore":2}"#
        let decodedMood = try JSONDecoder().decode(MoodCheckIn.self, from: Data(moodJSON.utf8))
        #expect(decodedMood.tags.isEmpty)
    }

    @Test("MoodCheckIn normalizes and deduplicates context tags")
    func moodCheckInNormalizesTags() {
        let mood = MoodCheckIn(
            moodScore: 4,
            energyScore: 4,
            stressScore: 2,
            tags: [" Sore ", "sore", "", "Great Sleep", "  "]
        )
        #expect(mood.tags == ["Sore", "Great Sleep"])
    }

    @Test("Supplement stack sorting breaks equal slot and minute ties by normalized name")
    func supplementSortTiesByName() throws {
        let first = try SupplementSchedule(
            name: "Zinc",
            amount: "10",
            unit: "mg",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        let second = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        let snapshot = WellnessRoutineSnapshot(
            activeSupplementSchedule: first,
            supplementStack: [first, second]
        )
        #expect(snapshot.allSupplements.map(\.name) == ["Creatine", "Zinc"])
    }

    @Test("WellnessRoutineSnapshot merges legacy active schedule and multi-supplement stack sorted by slot")
    func mergedSupplementStackSorting() throws {
        let evening = try SupplementSchedule(
            name: "Creatine",
            amount: "400",
            unit: "mg",
            scheduledMinuteOfDay: 540,
            timingSlot: .evening
        )
        let morning = try SupplementSchedule(
            name: "Zinc",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 540,
            timingSlot: .morning
        )
        let snapshot = WellnessRoutineSnapshot(
            activeSupplementSchedule: evening,
            supplementStack: [morning]
        )
        #expect(snapshot.allSupplements.map(\.name) == ["Zinc", "Creatine"])
        #expect(BodyMeasurementKind.bodyFatPercent.unit == "%")
    }

    @Test("AC-2: V60 retains serving volume alongside an adjusted caffeine amount")
    func v60ServingRetainsVolumeAndBrewRatio() throws {
        let serving = try #require(V60Serving(millilitres: 300))
        #expect(serving.coffeeGrams == 18)
        #expect(serving.estimatedCaffeineMilligrams == 135)
        #expect(V60Serving(millilitres: 0) == nil)

        let log = try CaffeineIntakeLog(
            milligrams: 120,
            source: .v60Filter,
            loggedAt: Date(timeIntervalSince1970: 1_760_000_000),
            servingMillilitres: serving.millilitres
        )
        let data = try JSONEncoder().encode(log)
        let reopened = try JSONDecoder().decode(CaffeineIntakeLog.self, from: data)
        #expect(reopened.servingMillilitres == 300)
        #expect(reopened.milligrams == 120)
    }

    @Test("AC-2 An explicit zero hydration target is invalid even with a valid bottle count")
    func zeroHydrationTarget() {
        #expect(throws: DomainValidationError.nonPositiveAmount(0)) {
            _ = try WaterRoutine(bottleAmountMillilitres: 500, dailyGoalMillilitres: 0, dailyBottleGoal: 4)
        }
    }

    @Test("Bottle-based water goal and caffeine exponential half-life decay work deterministically")
    func bottleGoalAndCaffeineDecay() throws {
        let routine = try WaterRoutine(bottleAmountMillilitres: 750, dailyBottleGoal: 2)
        #expect(routine.dailyBottleGoal == 2)
        #expect(routine.dailyGoalMillilitres == 1500)

        let tenAM = Date(timeIntervalSince1970: 1_735_300_000)
        let log = try CaffeineIntakeLog(
            milligrams: 200,
            source: .preWorkout,
            loggedAt: tenAM,
            notes: "Leg day"
        )
        #expect(log.remainingMilligrams(at: tenAM) == 200)
        let fiveHoursLater = tenAM.addingTimeInterval(5 * 3600)
        let remaining = log.remainingMilligrams(at: fiveHoursLater, halfLifeHours: 5.0)
        #expect(abs(remaining - 100.0) < 0.01)
        #expect(log.remainingMilligrams(at: tenAM.addingTimeInterval(-60), halfLifeHours: 5.0) == 0)
        let past36Hours = tenAM.addingTimeInterval(36 * 3600 + 1)
        #expect(log.remainingMilligrams(at: past36Hours, halfLifeHours: 10.0) > 15.0)
        #expect(throws: DomainValidationError.self) {
            _ = try WaterRoutine(bottleAmountMillilitres: 750, dailyBottleGoal: Int.max / 10)
        }
        let maxGoalRoutine = try WaterRoutine(
            bottleAmountMillilitres: 1,
            dailyGoalMillilitres: Int.max
        )
        #expect(maxGoalRoutine.dailyBottleGoal == Int.max)

        let blankCustom = try CaffeineIntakeLog(
            milligrams: 80,
            source: .custom,
            customSourceLabel: "   ",
            loggedAt: tenAM,
            notes: "   "
        )
        #expect(blankCustom.customSourceLabel == nil)
        #expect(blankCustom.notes == nil)
        #expect(blankCustom.displaySourceName == "Custom")

        let namedCustom = try CaffeineIntakeLog(
            milligrams: 90,
            source: .custom,
            customSourceLabel: " Yerba Mate ",
            loggedAt: tenAM,
            notes: " Afternoon "
        )
        #expect(namedCustom.customSourceLabel == "Yerba Mate")
        #expect(namedCustom.notes == "Afternoon")
        #expect(namedCustom.displaySourceName == "Yerba Mate")
    }

    @Test("Warmup ramp, micro plates, caffeine policy, routine load, and trial venue boundaries")
    func boundaryValidationChecks() {
        #expect(PlateCalculator.warmupRamp(workingLoadKg: 20, barWeightKg: 20).isEmpty)
        let microLoad = PlateCalculator.calculate(
            targetLoadKg: 20.002,
            barWeightKg: 20,
            availablePlatesKg: [0.001]
        )
        #expect(microLoad.platesPerSide == [PlateCount(weightKg: 0.001, countPerSide: 1)])
        #expect(throws: DomainValidationError.self) {
            _ = try CaffeinePolicy(dailyLimitMg: 0)
        }
        #expect(WorkoutRoutineExercise(exerciseName: "Pull-Up", defaultLoadKg: 0).defaultLoadKg == 0)
        let venueA = TrainingVenueProfile(id: "home", name: "Home Gym")
        let venueB = TrainingVenueProfile(id: "club", name: "Club Gym")
        let venuePrefs = TrainingVenuePreferences(
            venues: [venueA, venueB],
            defaultVenueID: venueA.id,
            explorationFrequencySessions: 3,
            suggestsTrials: true
        )
        #expect(venuePrefs.optionalTrialVenue(afterCompletedSessions: 0) == nil)
        let zeroFreqPrefs = TrainingVenuePreferences(
            venues: [venueA, venueB],
            defaultVenueID: venueA.id,
            explorationFrequencySessions: 0,
            suggestsTrials: true
        )
        #expect(zeroFreqPrefs.optionalTrialVenue(afterCompletedSessions: 3) == nil)
    }

    @Test("Supplement proposal includes a log at the exact 30-minute consistency boundary")
    func supplementProposalTriggersAtExact60MinuteShift() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let schedule = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480
        )
        let base = try #require(cal.date(
            bySettingHour: 23,
            minute: 0,
            second: 0,
            of: Date(timeIntervalSince1970: 1_735_603_200)
        ))
        var logs = try [0, 1, 2].map { offset -> SupplementIntakeLog in
            let day = try #require(cal.date(byAdding: .day, value: -offset, to: base))
            let nineAM = try #require(cal.date(bySettingHour: 9, minute: 0, second: 0, of: day))
            return try SupplementIntakeLog(
                scheduleID: schedule.id,
                scheduleName: schedule.name,
                amount: schedule.amount,
                unit: schedule.unit,
                loggedAt: nineAM.addingTimeInterval(offset == 2 ? -1800 : 0)
            )
        }
        let outlierDay = try #require(cal.date(byAdding: .day, value: -3, to: base))
        let outlierTime = try #require(cal.date(bySettingHour: 14, minute: 0, second: 0, of: outlierDay))
        try logs.append(SupplementIntakeLog(
            scheduleID: schedule.id,
            scheduleName: schedule.name,
            amount: schedule.amount,
            unit: schedule.unit,
            loggedAt: outlierTime
        ))
        let proposal = try SupplementRoutineProposalDetector.proposal(
            schedule: schedule,
            logs: logs,
            createdAt: base,
            calendar: cal
        )
        #expect(proposal?.proposedSchedule.scheduledMinuteOfDay == 540)
    }
}
