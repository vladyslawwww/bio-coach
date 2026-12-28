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

    @Test("WellnessRoutineSnapshot merges legacy active schedule and multi-supplement stack sorted by slot")
    func mergedSupplementStackSorting() throws {
        let evening = try SupplementSchedule(
            name: "Magnesium",
            amount: "400",
            unit: "mg",
            scheduledMinuteOfDay: 1290,
            timingSlot: .evening
        )
        let morning = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        let snapshot = WellnessRoutineSnapshot(
            activeSupplementSchedule: evening,
            supplementStack: [morning]
        )
        #expect(snapshot.allSupplements.map(\.name) == ["Creatine", "Magnesium"])
        #expect(BodyMeasurementKind.bodyFatPercent.unit == "%")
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
        let fiveHoursLater = tenAM.addingTimeInterval(5 * 3600)
        let remaining = log.remainingMilligrams(at: fiveHoursLater, halfLifeHours: 5.0)
        #expect(abs(remaining - 100.0) < 0.01)
        #expect(log.remainingMilligrams(at: tenAM.addingTimeInterval(-60), halfLifeHours: 5.0) == 0)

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
}
