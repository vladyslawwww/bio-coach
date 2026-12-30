import BioCoachDomain
import Foundation
import Testing

@Suite("TimeBudgetedMVSPlanner")
struct TimeBudgetedMVSPlannerTests {
    private static func sampleUpperRoutine() -> WorkoutRoutine {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        return WorkoutRoutine.starterPresets(now: now).first { $0.name == "Upper Body" }
            ?? WorkoutRoutine(name: "Upper Body", exercises: [], updatedAt: now)
    }

    @Test("Scales exercises, working sets, and rest intervals proportionally to gym time budget")
    func scalesVolumeWithAvailableMinutes() {
        let upper = Self.sampleUpperRoutine()
        let quick = TimeBudgetedMVSPlanner.plan(from: upper, availableMinutes: 20)
        let medium = TimeBudgetedMVSPlanner.plan(from: upper, availableMinutes: 35)
        let long = TimeBudgetedMVSPlanner.plan(from: upper, availableMinutes: 60)

        #expect(quick.availableMinutes == 20)
        #expect(quick.estimatedMinutes <= 22)
        #expect(quick.totalWorkingSets < medium.totalWorkingSets)
        #expect(medium.totalWorkingSets <= long.totalWorkingSets)
        #expect(quick.recommendedRestSeconds < long.recommendedRestSeconds)
        #expect(long.routine.exercises.count == upper.exercises.count)
        #expect(long.totalWorkingSets == upper.exercises.reduce(0) { $0 + $1.defaultSets })
    }

    @Test("Preserves original exercise order among selected high-priority movements")
    func preservesLogicalExerciseOrder() {
        let upper = Self.sampleUpperRoutine()
        let plan = TimeBudgetedMVSPlanner.plan(from: upper, availableMinutes: 30)
        let originalIndices = plan.routine.exercises.compactMap { picked in
            upper.exercises.firstIndex(where: { $0.id == picked.id })
        }
        #expect(originalIndices == originalIndices.sorted())
        #expect(plan.routine.name.contains("30m MVS"))
    }

    @Test("Clamps extreme inputs and handles empty routines safely")
    func clampsBudgetAndHandlesEmptyRoutine() {
        let upper = Self.sampleUpperRoutine()
        let clampedLow = TimeBudgetedMVSPlanner.plan(from: upper, availableMinutes: 2)
        #expect(clampedLow.availableMinutes == 10)
        #expect(!clampedLow.routine.exercises.isEmpty)

        let empty = WorkoutRoutine(name: "Empty", exercises: [], updatedAt: Date(timeIntervalSince1970: 1))
        let emptyPlan = TimeBudgetedMVSPlanner.plan(from: empty, availableMinutes: 30)
        #expect(emptyPlan.totalWorkingSets == 0)
        #expect(emptyPlan.estimatedMinutes == 0)
    }

    @Test("Mesocycle time-budget MVS adapts exercise and set count to available minutes")
    func mesocycleTimeBudgetCompression() {
        let plan = MesocycleEngine.buildPlan(
            template: .upperLower4x,
            totalWeeks: 4,
            createdAt: Date(timeIntervalSince1970: 1_760_000_000)
        )
        let day = plan.days[0]
        let shortDay = MesocycleEngine.compressForTimeBudget(day: day, availableMinutes: 20)
        let mediumDay = MesocycleEngine.compressForTimeBudget(day: day, availableMinutes: 45)
        let shortSets = shortDay.slots.reduce(0) { $0 + $1.targetSets }
        let mediumSets = mediumDay.slots.reduce(0) { $0 + $1.targetSets }
        #expect(shortDay.title.contains("20-min MVS"))
        #expect(mediumDay.title.contains("45-min MVS"))
        #expect(shortSets < mediumSets)
    }
}
