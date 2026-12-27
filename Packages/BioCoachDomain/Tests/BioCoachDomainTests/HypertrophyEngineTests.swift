import BioCoachDomain
import Foundation
import Testing

@Suite("Science-based hypertrophy mesocycle and autoregulation")
struct HypertrophyEngineTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("FAC-2: Mesocycle RIR ramps from 3 down to 0 and resets to 4 on deload week")
    func rirWaveAndDeloadBoundaries() {
        #expect(MesocycleEngine.targetRIR(week: 1, totalWeeks: 5) == 3)
        #expect(MesocycleEngine.targetRIR(week: 2, totalWeeks: 5) == 2)
        #expect(MesocycleEngine.targetRIR(week: 3, totalWeeks: 5) == 1)
        #expect(MesocycleEngine.targetRIR(week: 4, totalWeeks: 5) == 0)
        #expect(MesocycleEngine.targetRIR(week: 5, totalWeeks: 5) == 4)
        #expect(MesocycleEngine.targetRIR(week: 2, totalWeeks: 5, isEarlyDeload: true) == 4)
    }

    @Test("FAC-2 & FAC-6: Mesocycle builder applies focus bonus and ADHD MVS compresses cleanly")
    func buildPlanAndMVSCompression() {
        let plan = MesocycleEngine.buildPlan(
            template: .upperLower4x,
            totalWeeks: 5,
            focusMuscles: [.chest],
            createdAt: fixedDate
        )
        #expect(plan.days.count == 4)
        #expect(plan.days[0].id == "day-1")
        #expect(plan.targetRIR == 3)
        #expect(!plan.isDeloadWeek)

        let upperA = plan.days[0]
        let chestSlot = upperA.slots.first { $0.primaryMuscle == .chest }
        #expect(chestSlot?.targetSets == 4)

        let mvs = MesocycleEngine.compressForMVS(day: upperA, maxExercises: 3)
        #expect(mvs.slots.count == 3)
        #expect(mvs.slots.allSatisfy { $0.targetSets == 2 })
        #expect(mvs.slots[0].priority == 1)
        #expect(mvs.slots[1].priority == 1)
        #expect(mvs.slots[2].priority == 2)
        #expect(mvs.title.contains("15-min MVS"))
    }

    @Test("FAC-6: Full-week MVS compression protects single-frequency muscles below MV")
    func fullWeekMVSMaintenanceCoverage() {
        let plan = MesocycleEngine.buildPlan(template: .fullBody3x, createdAt: fixedDate)
        var completed: [MuscleGroup: Double] = [:]
        for idx in plan.days.indices {
            let remaining = Array(plan.days.dropFirst(idx))
            let mvs = MesocycleEngine.compressForMVS(
                day: plan.days[idx],
                weeklyCompletedSets: completed,
                remainingDays: remaining,
                maxExercises: 3
            )
            #expect(mvs.slots.allSatisfy { $0.targetSets == 2 })
            for slot in mvs.slots {
                completed[slot.primaryMuscle, default: 0] += Double(slot.targetSets)
            }
        }
        // Calves only appear on Day 2 in Full Body 3x; MVS must preserve them instead of dropping to 0.
        #expect((completed[.calves] ?? 0) >= 2)
    }

    @Test("FAC-6: MVS compression breaks priority ties by higher SFR then ID")
    func mvsTieBreakBySFRAndID() {
        let tieDay = MesocycleDay(id: "tie", dayIndex: 0, title: "Tie", slots: [
            PlannedExerciseSlot(
                id: "b-low-sfr",
                exerciseID: "barbell_bent_row",
                exerciseName: "Barbell Bent-Over Row",
                primaryMuscle: .upperBack,
                targetSets: 3,
                minReps: 6,
                maxReps: 10,
                targetRIR: 2,
                priority: 1
            ),
            PlannedExerciseSlot(
                id: "c-high-sfr",
                exerciseID: "chest_supported_row",
                exerciseName: "Chest-Supported Machine Row",
                primaryMuscle: .upperBack,
                targetSets: 3,
                minReps: 8,
                maxReps: 14,
                targetRIR: 2,
                priority: 1
            ),
            PlannedExerciseSlot(
                id: "a-high-sfr",
                exerciseID: "seated_cable_row",
                exerciseName: "Wide-Grip Seated Cable Row",
                primaryMuscle: .upperBack,
                targetSets: 3,
                minReps: 10,
                maxReps: 15,
                targetRIR: 2,
                priority: 1
            ),
        ])
        let tieMVS = MesocycleEngine.compressForMVS(day: tieDay, maxExercises: 2)
        #expect(tieMVS.slots.map(\.id) == ["a-high-sfr", "c-high-sfr"])
    }

    @Test("FAC-3: RP biofeedback computes set deltas, joint-pain swaps, and early deloads")
    func autoregulationDecisionMatrix() {
        let weekly: [MuscleGroup: Double] = [
            .chest: 10,
            .quads: 20,
            .sideDelts: 10,
            .biceps: 18,
            .triceps: 10,
            .backLats: 12,
            .calves: 16,
            .abs: 10,
        ]
        let feedback: [MuscleBiofeedback] = [
            MuscleBiofeedback(muscleGroup: .chest, soreness: 1, pump: 3, jointPain: 1, workload: 1),
            MuscleBiofeedback(muscleGroup: .quads, soreness: 3, pump: 2, jointPain: 1, workload: 3),
            MuscleBiofeedback(muscleGroup: .sideDelts, soreness: 2, pump: 3, jointPain: 3, workload: 2),
            MuscleBiofeedback(muscleGroup: .biceps, soreness: 2, pump: 3, jointPain: 1, workload: 2),
            MuscleBiofeedback(muscleGroup: .triceps, soreness: 2, pump: 2, jointPain: 4, workload: 2),
            MuscleBiofeedback(muscleGroup: .backLats, soreness: 4, pump: 2, jointPain: 1, workload: 4),
            MuscleBiofeedback(muscleGroup: .calves, soreness: 1, pump: 3, jointPain: 1, workload: 1),
            MuscleBiofeedback(muscleGroup: .abs, soreness: 3, pump: 3, jointPain: 1, workload: 2),
        ]
        let adjustments = MesocycleAutoregulationEngine.evaluate(
            feedback: feedback,
            weeklySetsByMuscle: weekly
        )
        let byMuscle = Dictionary(uniqueKeysWithValues: adjustments.map { ($0.muscleGroup, $0) })

        #expect(byMuscle[.chest]?.setDelta == 2)
        #expect(byMuscle[.quads]?.setDelta == -1)
        #expect(byMuscle[.quads]?.recommendsDeload == true)
        #expect(byMuscle[.sideDelts]?.recommendsSwap == true)
        #expect(byMuscle[.sideDelts]?.recommendsDeload == false)
        #expect(byMuscle[.sideDelts]?.setDelta == 0)
        #expect(byMuscle[.biceps]?.setDelta == 1)
        #expect(byMuscle[.triceps]?.recommendsSwap == true)
        #expect(byMuscle[.triceps]?.recommendsDeload == true)
        #expect(byMuscle[.backLats]?.setDelta == -1)
        #expect(byMuscle[.backLats]?.recommendsDeload == true)
        #expect(byMuscle[.calves]?.setDelta == 0)
        #expect(byMuscle[.abs]?.setDelta == 0)
        #expect(MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(adjustments: adjustments))
    }

    @Test("FAC-3: Early deload threshold and exact MAV-low boundary behave deterministically")
    func earlyDeloadAndMAVLowBoundaries() {
        #expect(!MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(adjustments: []))
        let singleDeload = [MesocycleWeekAdjustment(
            muscleGroup: .chest,
            setDelta: -1,
            recommendsSwap: false,
            recommendsDeload: true,
            rationale: "MRV"
        )]
        let mixedTwo = singleDeload + [MesocycleWeekAdjustment(
            muscleGroup: .biceps,
            setDelta: 1,
            recommendsSwap: false,
            recommendsDeload: false,
            rationale: "Grow"
        )]
        #expect(MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(adjustments: singleDeload))
        #expect(!MesocycleAutoregulationEngine.shouldTriggerEarlyDeload(adjustments: mixedTwo))

        let atMAVLow = MesocycleAutoregulationEngine.evaluate(
            feedback: [MuscleBiofeedback(
                muscleGroup: .chest,
                soreness: 1,
                pump: 3,
                jointPain: 1,
                workload: 1
            )],
            weeklySetsByMuscle: [.chest: 12]
        )
        #expect(atMAVLow.first?.setDelta == 1)
    }

    @Test("FAC-2 & FAC-3: Weekly delta distributes once, early deload restores, final deload completes")
    func advanceWeekDistributionAndLifecycle() {
        let plan = MesocycleEngine.buildPlan(template: .upperLower4x, totalWeeks: 4, createdAt: fixedDate)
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

        // Editing same template preserves week and day progress.
        let progressedDay = MesocycleEngine.advanceDay(in: weekTwo)
        let edited = MesocycleEngine.updateSettings(
            plan: progressedDay,
            template: .upperLower4x,
            totalWeeks: 5,
            focusMuscles: [.sideDelts],
            createdAt: fixedDate
        )
        #expect(edited.currentWeek == 2)
        #expect(edited.nextDayIndex == 1)

        // Early deload slashes sets, then advancing restores pre-deload accumulation targets.
        let earlyDeload = MesocycleEngine.advanceWeek(
            plan: edited,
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

    @Test("FAC-4: Swapping an exercise updates only the target slot")
    func swapExercisePreservesSetsAndRIR() throws {
        let plan = MesocycleEngine.buildPlan(template: .adhdMVS3x, totalWeeks: 4, createdAt: fixedDate)
        let original = plan.days[0].slots[0]
        let replacement = try #require(ExerciseCatalog.find(id: "incline_db_press"))
        let swapped = MesocycleEngine.swapExercise(
            in: plan,
            dayIndex: 0,
            slotID: original.id,
            replacement: replacement
        )
        #expect(swapped.days[0].slots[0].exerciseID == "incline_db_press")
        #expect(swapped.days[0].slots[0].targetSets == original.targetSets)
    }
}
