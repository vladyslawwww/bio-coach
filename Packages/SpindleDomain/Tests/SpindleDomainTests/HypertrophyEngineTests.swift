import Foundation
import SpindleDomain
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

    @Test("FAC-2 & FAC-6: Mesocycle builder applies the focus bonus")
    func buildPlanWithFocus() {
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
            MuscleBiofeedback(muscleGroup: .backLats, soreness: 4, pump: 2, jointPain: 3, workload: 4),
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
}
