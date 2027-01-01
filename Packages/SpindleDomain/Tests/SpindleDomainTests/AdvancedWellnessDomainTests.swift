import Foundation
import SpindleDomain
import Testing

@Suite("Advanced Wellness & Biometrics Domain Models")
struct AdvancedWellnessDomainTests {
    @Test("Beverage kinds compute accurate effective hydration millilitres")
    func beverageHydrationFactors() throws {
        let timestamp = Date(timeIntervalSince1970: 1_735_300_000)
        let water = try WaterIntakeLog(
            amountMillilitres: 500,
            beverageKind: .water,
            loggedAt: timestamp
        )
        let coffee = try WaterIntakeLog(
            amountMillilitres: 250,
            beverageKind: .coffee,
            loggedAt: timestamp
        )
        let electrolytes = try WaterIntakeLog(
            amountMillilitres: 500,
            beverageKind: .electrolytes,
            loggedAt: timestamp
        )
        #expect(water.effectiveHydrationMillilitres == 500)
        #expect(coffee.effectiveHydrationMillilitres == 200)
        #expect(electrolytes.effectiveHydrationMillilitres == 550)
        #expect(BeverageKind.tea.hydrationPercent == 95)
        #expect(BeverageKind.water.effectiveMillilitres(rawAmount: 0) == 0)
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
            supplements: [first, second]
        )
        #expect(snapshot.supplements.map(\.name) == ["Creatine", "Zinc"])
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

    @Test("Warmup ramp, micro plates, caffeine policy, and routine load boundaries")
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
    }
}
