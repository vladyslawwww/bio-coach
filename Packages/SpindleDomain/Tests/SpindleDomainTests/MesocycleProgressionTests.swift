import Foundation
import SpindleDomain
import Testing

@Suite("Mesocycle week progression, deload, and exercise swap")
struct MesocycleProgressionTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("FAC-2 & FAC-3: Reaching the deload week slashes sets and positive delta never overshoots")
    func deloadAndExactPositiveDelta() {
        let fb = MesocycleEngine.buildPlan(template: .fullBody3x, totalWeeks: 5, createdAt: fixedDate)
        let calfDelta = [MesocycleWeekAdjustment(
            muscleGroup: .calves,
            setDelta: 2,
            recommendsSwap: false,
            recommendsDeload: false,
            rationale: "Add 2 sets."
        )]
        let wk2 = MesocycleEngine.advanceWeek(plan: fb, adjustments: calfDelta)
        let calfSets = wk2.days.flatMap(\.slots)
            .filter { $0.primaryMuscle == .calves }
            .reduce(0) { $0 + $1.targetSets }
        #expect(calfSets == 5)

        let wk3 = MesocycleEngine.advanceWeek(plan: wk2, adjustments: [])
        let wk4 = MesocycleEngine.advanceWeek(plan: wk3, adjustments: [])
        let shortened = MesocycleEngine.advanceWeek(plan: wk4, adjustments: [])
        #expect(shortened.isDeloadWeek)
        #expect(shortened.targetRIR == 4)
        #expect(shortened.nextDayIndex == 0)
        // Day 2 had 5 calf sets (slashed to 2) + four 3-set slots (slashed to 1 each) = 6 total deload sets.
        #expect(shortened.days.map(\.totalTargetSets) == [5, 6, 5])
    }

    @Test("FAC-2 & FAC-3: Weekly delta distributes once, early deload restores, final deload completes")
    func advanceWeekDistributionAndLifecycle() {
        let plan = MesocycleEngine.buildPlan(template: .upperLower4x, totalWeeks: 5, createdAt: fixedDate)
        let chestBefore = plan.days.flatMap(\.slots)
            .filter { $0.primaryMuscle == .chest }
            .reduce(0) { $0 + $1.targetSets }
        let addTwoChest = [MesocycleWeekAdjustment(
            muscleGroup: .chest,
            setDelta: 2,
            recommendsSwap: false,
            recommendsDeload: false,
            rationale: "Add 2 weekly sets."
        )]
        let weekTwo = MesocycleEngine.advanceWeek(plan: plan, adjustments: addTwoChest)
        let chestAfter = weekTwo.days.flatMap(\.slots)
            .filter { $0.primaryMuscle == .chest }
            .reduce(0) { $0 + $1.targetSets }
        #expect(weekTwo.currentWeek == 2)
        #expect(chestAfter == chestBefore + 2)

        let progressedDay = MesocycleEngine.advanceDay(in: weekTwo)
        #expect(progressedDay.currentWeek == 2)
        #expect(progressedDay.nextDayIndex == 1)

        let earlyDeload = MesocycleEngine.advanceWeek(
            plan: progressedDay,
            adjustments: [],
            triggerEarlyDeload: true
        )
        #expect(earlyDeload.isDeloadWeek && earlyDeload.targetRIR == 4 && earlyDeload.preDeloadDays != nil)

        let weekFour = MesocycleEngine.advanceWeek(plan: earlyDeload, adjustments: [])
        let chestRestored = weekFour.days.flatMap(\.slots)
            .filter { $0.primaryMuscle == .chest }
            .reduce(0) { $0 + $1.targetSets }
        #expect(chestRestored == chestAfter)

        let scheduledDeload = MesocycleEngine.advanceWeek(plan: weekFour, adjustments: [])
        #expect(scheduledDeload.currentWeek == 5 && scheduledDeload.isDeloadWeek && !scheduledDeload
            .isCompleted)
        #expect(MesocycleEngine.advanceWeek(plan: scheduledDeload, adjustments: []).isCompleted)
    }

    @Test("A negative weekly set adjustment reduces the targeted muscle volume")
    func negativeSetAdjustmentReducesVolume() {
        let plan = MesocycleEngine.buildPlan(template: .upperLower4x, totalWeeks: 4, createdAt: fixedDate)
        let chestBefore = plan.days.flatMap(\.slots)
            .filter { $0.primaryMuscle == .chest }
            .reduce(0) { $0 + $1.targetSets }
        let adjustment = MesocycleWeekAdjustment(
            muscleGroup: .chest,
            setDelta: -2,
            recommendsSwap: false,
            recommendsDeload: false,
            rationale: "Reduce weekly chest volume."
        )

        let nextWeek = MesocycleEngine.advanceWeek(plan: plan, adjustments: [adjustment])
        let chestAfter = nextWeek.days.flatMap(\.slots)
            .filter { $0.primaryMuscle == .chest }
            .reduce(0) { $0 + $1.targetSets }

        #expect(chestBefore > MuscleGroup.chest.defaultLandmarks.mv + 2)
        #expect(chestAfter == chestBefore - 2)
    }

    @Test("FAC-4: Swapping an exercise updates only the target slot")
    func swapExercisePreservesSetsAndRIR() throws {
        let plan = MesocycleEngine.buildPlan(template: .adhdMVS3x, totalWeeks: 4, createdAt: fixedDate)
        let original = plan.days[0].slots[0]
        let replacement = try #require(ExerciseCatalog.find(id: "incline_db_press"))
        let swapped = MesocycleEngine.swapExercise(
            in: plan,
            dayIndex: 0,
            exerciseID: original.exerciseID,
            replacement: replacement
        )
        #expect(swapped.days[0].slots[0].exerciseID == "incline_db_press")
        #expect(swapped.days[0].slots[0].targetSets == original.targetSets)
        #expect(swapped.days[0].slots[0].targetRIR == original.targetRIR)
        #expect(swapped.days[0].slots[0].minReps == replacement.minReps)
        #expect(Array(swapped.days[0].slots.dropFirst()) == Array(plan.days[0].slots.dropFirst()))
        #expect(Array(swapped.days.dropFirst()) == Array(plan.days.dropFirst()))
    }

    @Test func fiveDaySplitNamesTheAdditionalArmsDay() {
        let split = MesocycleSplitTemplate.upperLowerArms5x
        #expect(split.displayName == "Upper / Lower + Arms 5x")
        #expect(split.daysPerWeek == 5)
    }

    @Test func earlyDeloadRequiresTwoDeloadVotesAndStillAcceptsOneRepeatedVote() {
        let adjustments = [
            MesocycleWeekAdjustment(
                muscleGroup: .chest,
                setDelta: 0,
                recommendsSwap: false,
                recommendsDeload: true,
                rationale: "Deload"
            ),
            MesocycleWeekAdjustment(
                muscleGroup: .backLats,
                setDelta: 0,
                recommendsSwap: false,
                recommendsDeload: true,
                rationale: "Deload"
            ),
        ]
        #expect(MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(adjustments: adjustments))
        #expect(MesocycleAutoregulationEngine
            .shouldTriggerEarlyDeload(adjustments: Array(adjustments.prefix(1))))
    }

    @Test func advanceDayCyclesForwardThroughEveryDayInPlan() {
        let day0 = MesocycleEngine.buildPlan(template: .fullBody3x, totalWeeks: 4, createdAt: fixedDate)
        let day1 = MesocycleEngine.advanceDay(in: day0)
        let day2 = MesocycleEngine.advanceDay(in: day1)
        let wrapped = MesocycleEngine.advanceDay(in: day2)

        #expect(day0.nextDayIndex == 0)
        #expect(day1.nextDayIndex == 1)
        #expect(day2.nextDayIndex == 2)
        #expect(wrapped.nextDayIndex == 0)
    }

    @Test(arguments: [-1, 1])
    func volumeAdjustmentPrefersFirstSlotWhenBothHaveEqualSets(_ change: Int) {
        let equalSlots = ["first", "second"].map { id in
            PlannedExerciseSlot(
                id: id,
                exerciseID: "machine_chest_press",
                exerciseName: "Machine Chest Press",
                primaryMuscle: .chest,
                targetSets: 3,
                minReps: 8,
                maxReps: 12,
                targetRIR: 2
            )
        }
        let plan = MesocyclePlan(
            name: "Equal slots",
            template: .fullBody3x,
            days: [MesocycleDay(id: "day", dayIndex: 0, title: "Day", slots: equalSlots)],
            createdAt: fixedDate
        )
        let adjustment = MesocycleWeekAdjustment(
            muscleGroup: .chest,
            setDelta: change,
            recommendsSwap: false,
            recommendsDeload: false,
            rationale: "Adjust volume"
        )
        let updated = MesocycleEngine.advanceWeek(plan: plan, adjustments: [adjustment])
        #expect(updated.days.flatMap(\.slots).map(\.targetSets) == [3 + change, 3])
    }

    @Test func setAdjustmentStopsAtSixAndOneBoundary() {
        let plan = MesocycleEngine.buildPlan(template: .upperLower4x, totalWeeks: 4, createdAt: fixedDate)
        let chestSlots = plan.days.flatMap(\.slots).filter { $0.primaryMuscle == .chest }
        #expect(!chestSlots.isEmpty)
        #expect(chestSlots.allSatisfy { $0.targetSets >= 1 && $0.targetSets <= 6 })
        let adjusted = MesocycleEngine.advanceWeek(
            plan: plan,
            adjustments: [
                MesocycleWeekAdjustment(
                    muscleGroup: .chest,
                    setDelta: 20,
                    recommendsSwap: false,
                    recommendsDeload: false,
                    rationale: "Large positive adjustment"
                ),
            ]
        )
        let adjustedChest = adjusted.days.flatMap(\.slots).filter { $0.primaryMuscle == .chest }
        #expect(adjustedChest.allSatisfy { $0.targetSets <= 6 })
        #expect(adjustedChest.allSatisfy { $0.targetSets >= 1 })
    }

    @Test("A swap made during an early deload stays after normal training resumes")
    func swapDuringEarlyDeload() throws {
        let plan = MesocycleEngine.buildPlan(template: .adhdMVS3x, totalWeeks: 5, createdAt: fixedDate)
        let deload = MesocycleEngine.advanceWeek(plan: plan, adjustments: [], triggerEarlyDeload: true)
        let replacement = try #require(ExerciseCatalog.find(id: "incline_db_press"))
        let swapped = MesocycleEngine.swapExercise(
            in: deload,
            dayIndex: 0,
            exerciseID: plan.days[0].slots[0].exerciseID,
            replacement: replacement
        )
        let resumed = MesocycleEngine.advanceWeek(plan: swapped, adjustments: [])
        #expect(resumed.days[0].slots[0].exerciseID == "incline_db_press")
        #expect(resumed.days[0].slots[0].targetSets == plan.days[0].slots[0].targetSets)
    }
}
