import BioCoachDomain
import Foundation
import Testing

@Suite("Balanced training coverage")
struct TrainingCoveragePlannerTests {
    private func history(
        exercise: String,
        reps: Int,
        rir: Int,
        setCount: Int = 1
    ) throws -> [WorkoutSession] {
        let sets = try (0 ..< setCount).map { _ in
            try ExerciseSetLog(
                exerciseName: exercise,
                loadKg: 60,
                reps: reps,
                rir: rir,
                mindMuscleConnection: 3,
                perceivedTension: 3
            )
        }
        return [WorkoutSession(
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 40,
            sets: sets
        )]
    }

    @Test("A 15-minute plan covers each major movement group with one set")
    func shortPlanKeepsBalancedCoverage() {
        let plan = TrainingCoveragePlanner.plan(equipment: .dumbbells, availableMinutes: 15, history: [])

        #expect(plan.map(\.group) == TrainingCoverageGroup.allCases)
        #expect(plan.allSatisfy { $0.recommendation.target.sets == 1 })
        #expect(plan.map { $0.recommendation.exerciseName } == [
            "Goblet Squat", "Dumbbell Romanian Deadlift", "Dumbbell Floor Press",
            "One-Arm Dumbbell Row", "Dead Bug",
        ])
    }

    @Test("Available time scales prescribed sets without dropping movement groups")
    func timeScalesSets() {
        let halfHour = TrainingCoveragePlanner.plan(equipment: .bodyweight, availableMinutes: 30, history: [])
        let fullHour = TrainingCoveragePlanner.plan(equipment: .bodyweight, availableMinutes: 60, history: [])

        #expect(halfHour.allSatisfy { $0.recommendation.target.sets == 2 })
        #expect(fullHour.allSatisfy { $0.recommendation.target.sets == 3 })
        #expect(halfHour.map(\.group) == fullHour.map(\.group))
    }

    @Test("Exercise targets reuse performance and recovery progression")
    func usesProgressionAndRecoveryEvidence() throws {
        let gainHistory = try history(exercise: "Leg Press", reps: 12, rir: 1)
        let gainPlan = TrainingCoveragePlanner.plan(
            equipment: .gym,
            availableMinutes: 30,
            history: gainHistory
        )
        let gain = try #require(gainPlan.first)
        #expect(gain.recommendation.action == .progressLoad)
        #expect(gain.recommendation.target.loadKg == 62.5)

        let holdHistory = try history(exercise: "Leg Press", reps: 12, rir: 0)
        let holdPlan = TrainingCoveragePlanner.plan(
            equipment: .gym,
            availableMinutes: 30,
            history: holdHistory
        )
        #expect(holdPlan.first?.recommendation.action == .holdLoad)

        let reducePlan = try TrainingCoveragePlanner.plan(
            equipment: .gym,
            availableMinutes: 45,
            history: history(exercise: "Leg Press", reps: 12, rir: 1, setCount: 3),
            feedback: TrainingRecoveryFeedback(soreness: 4, energy: 4)
        )
        #expect(reducePlan.first?.recommendation.action == .reduceVolume)
        #expect(reducePlan.first?.recommendation.target.sets == 2)

        let deloadPlan = try TrainingCoveragePlanner.plan(
            equipment: .gym,
            availableMinutes: 45,
            history: history(exercise: "Leg Press", reps: 12, rir: 1, setCount: 3),
            feedback: TrainingRecoveryFeedback(soreness: 5, energy: 4)
        )
        #expect(deloadPlan.first?.recommendation.action == .deload)
        #expect(deloadPlan.first?.recommendation.target.sets == 2)
    }

    @Test("A user override replaces the target while preserving the deterministic rationale")
    func manualOverrideRetainsReason() throws {
        let plan = try TrainingCoveragePlanner.plan(
            equipment: .gym,
            availableMinutes: 30,
            history: history(exercise: "Leg Press", reps: 12, rir: 1)
        )
        let recommendation = try #require(plan.first?.recommendation)
        let custom = recommendation.overridden(loadKg: 55, reps: 10, sets: 1)

        #expect(custom.isOverridden)
        #expect(custom.target == TrainingSetTarget(loadKg: 55, reps: 10, sets: 1))
        #expect(custom.explanation.contains("top of the rep range"))
    }
}
