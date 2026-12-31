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

    @Test("Longer rest is given only while every chosen set still fits the time")
    func restGrowsUntilTheTimeIsUsed() {
        let routine = WorkoutRoutine(
            name: "Five lifts",
            exercises: (1 ... 5).map {
                WorkoutRoutineExercise(exerciseName: "Lift \($0)", defaultSets: 3, restSeconds: 120)
            },
            updatedAt: Date(timeIntervalSince1970: 1_760_000_000)
        )
        // 30 min leaves 1590 s of work. 14 sets need 1005 s plus nine rests, so 65 s fits and 70 s does not.
        let plan = TimeBudgetedMVSPlanner.plan(from: routine, availableMinutes: 30)
        #expect(plan.totalWorkingSets == 14)
        #expect(plan.recommendedRestSeconds == 65)
    }

    @Test("Preserves original exercise order among selected high-priority movements")
    func preservesLogicalExerciseOrder() {
        let upper = Self.sampleUpperRoutine()
        let plan = TimeBudgetedMVSPlanner.plan(from: upper, availableMinutes: 30)
        let originalIndices = plan.routine.exercises.compactMap { picked in
            upper.exercises.firstIndex(where: { $0.id == picked.id })
        }
        #expect(originalIndices == originalIndices.sorted())
        #expect(plan.routine.name.contains("30 min"))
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
        #expect(shortDay.title.contains("20 min"))
        #expect(mediumDay.title.contains("45 min"))
        #expect(shortSets < mediumSets)
    }

    @Test("Handles duplicate exercise and slot IDs without trapping")
    func handlesDuplicateIDsSafely() {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let dupID = UUID()
        let routine = WorkoutRoutine(
            name: "Duplicate IDs",
            exercises: [
                WorkoutRoutineExercise(
                    id: dupID,
                    exerciseName: "Bench Press",
                    defaultSets: 4,
                    restSeconds: 90
                ),
                WorkoutRoutineExercise(
                    id: dupID,
                    exerciseName: "Barbell Row",
                    defaultSets: 4,
                    restSeconds: 90
                ),
            ],
            updatedAt: now
        )
        let planned = TimeBudgetedMVSPlanner.plan(from: routine, availableMinutes: 30)
        #expect(planned.routine.exercises.count == 2)
        #expect(planned.totalWorkingSets >= 4)
    }

    @Test("Mesocycle time-budget compression handles duplicate slot IDs safely")
    func mesocycleHandlesDuplicateSlotIDs() {
        let slotA = PlannedExerciseSlot(
            id: "dup-slot",
            exerciseID: "bench_press",
            exerciseName: "Bench Press",
            primaryMuscle: .chest,
            targetSets: 4,
            minReps: 6,
            maxReps: 10,
            targetRIR: 2,
            priority: 1
        )
        let slotB = PlannedExerciseSlot(
            id: "dup-slot",
            exerciseID: "barbell_row",
            exerciseName: "Barbell Row",
            primaryMuscle: .upperBack,
            targetSets: 3,
            minReps: 8,
            maxReps: 12,
            targetRIR: 2,
            priority: 2
        )
        let day = MesocycleDay(id: "d1", dayIndex: 0, title: "Upper", slots: [slotA, slotB])
        let compressed = MesocycleEngine.compressForTimeBudget(day: day, availableMinutes: 30)
        #expect(compressed.slots.count == 2)
    }

    @Test("Uses per-exercise rest for short-rest sets and keeps working sets monotonic across budgets")
    func respectsShortRestsAndMonotonicVolume() {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let shortRestRoutine = WorkoutRoutine(
            name: "Short Rest",
            exercises: [
                WorkoutRoutineExercise(
                    exerciseName: "Lateral Raise",
                    defaultSets: 6,
                    defaultReps: 12,
                    restSeconds: 15
                ),
            ],
            updatedAt: now
        )
        let tenMin = TimeBudgetedMVSPlanner.plan(from: shortRestRoutine, availableMinutes: 10)
        #expect(tenMin.totalWorkingSets == 6)

        let upper = Self.sampleUpperRoutine()
        var previousSets = 0
        for mins in 10 ... 120 {
            let current = TimeBudgetedMVSPlanner.plan(from: upper, availableMinutes: mins)
            #expect(current.totalWorkingSets >= previousSets)
            previousSets = current.totalWorkingSets
        }
    }

    @Test("Monotonic set count holds across randomized multi-exercise mixed-rest routines")
    func randomizedMixedRestMonotonicity() {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let restPool = [15, 30, 45, 60, 90, 120]
        var state: UInt32 = 663
        func next(_ bound: Int) -> Int {
            state = 1_664_525 &* state &+ 1_013_904_223
            return Int(state >> 16) % bound
        }
        for _ in 0 ..< 40 {
            let exercises = (0 ..< (2 + next(8))).map { idx in
                WorkoutRoutineExercise(
                    exerciseName: "Custom \(idx)",
                    defaultSets: 1 + next(10),
                    restSeconds: restPool[next(restPool.count)]
                )
            }
            let routine = WorkoutRoutine(name: "Mixed", exercises: exercises, updatedAt: now)
            var prev = 0
            for mins in [10, 14, 15, 20, 21, 30, 35, 45, 60, 75, 90] {
                let planned = TimeBudgetedMVSPlanner.plan(from: routine, availableMinutes: mins)
                #expect(planned.totalWorkingSets >= prev)
                prev = planned.totalWorkingSets
            }
        }
    }
}
